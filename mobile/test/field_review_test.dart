import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:fairway/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('background during camera discovery closes capture', (
    tester,
  ) async {
    final devices = Completer<List<CameraDescription>>();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Capture(
                  hint: 'hint',
                  lang: 0,
                  backlight: false,
                  autoStart: true,
                  failure: 'failed',
                  denied: 'denied',
                  devices: () => devices.future,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Capture), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    devices.complete([]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(Capture), findsNothing);
  });
  test('background cancels delayed automatic start', () async {
    final attempt = CaptureAttempt();
    final safe = Completer<bool>();
    var starts = 0;
    final result = attempt.start(safe.future, () => true, () async {
      starts++;
    }, () async {});
    attempt.cancel();
    safe.complete(true);
    await result;
    expect(starts, 0);
  });
  testWidgets('late start stops and releases once', (tester) async {
    final attempt = CaptureAttempt();
    final start = Completer<void>();
    final events = <String>[];
    final result = attempt.start(
      Future.value(true),
      () => true,
      () => start.future,
      () async {
        events.add('stop');
        events.add('dispose');
      },
    );
    final check = expectLater(result, throwsA(isA<TimeoutException>()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 13));
    await check;
    expect(attempt.cancelled, isTrue);
    start.complete();
    await tester.pump();
    expect(events, ['stop', 'dispose']);
  });
  testWidgets('stop timeout releases and ignores late movie', (tester) async {
    final attempt = CaptureAttempt();
    final stop = Completer<String>();
    var released = 0;
    final check = expectLater(
      attempt.stop(stop.future, () async {
        released++;
      }),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump(const Duration(seconds: 13));
    await check;
    stop.complete('late');
    await tester.pump();
    expect(released, 1);
    expect(attempt.cancelled, isTrue);
  });
  late Directory dir;
  late File clip;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    clip = File('${dir.path}/1.mp4')..writeAsStringSync('movie');
  });
  tearDown(() => dir.delete(recursive: true));
  test('replay preserves first CSV and legacy origin', () async {
    final first = {'id': 1, 'device': 'A', 'hits': 1, 'ms': 20};
    final next = {'id': 1, 'device': 'B', 'hits': 2, 'ms': 900};
    await persist(clip, first);
    await persist(clip, measurement(await readMeta(clip), next, history: true));
    final reviewed = (await readMeta(clip))!;
    expect(csv([reviewed]), csv([first]));
    expect(reviewed['replay']['ms'], 900);
    expect(measurement(null, next, history: true)['device'], 'unknown');
  });
  test('annotation failure preserves input and saved state', () async {
    final current = {'actual': 1};
    final input = {'actual': '2'};
    await persist(clip, current);
    Directory('${metadata(clip).path}.tmp').createSync();
    await expectLater(
      saveLabels(clip, current, input),
      throwsA(isA<FileSystemException>()),
    );
    expect(current['actual'], 1);
    expect(input['actual'], '2');
    expect((await readMeta(clip))!['actual'], 1);
  });
  test('failed sidecar staging leaves movie and labels intact', () async {
    await persist(clip, {'actual': 1});
    Directory('${metadata(clip).path}.deleting').createSync();
    await expectLater(deleteClip(clip), throwsA(isA<FileSystemException>()));
    expect(clip.readAsStringSync(), 'movie');
    expect((await readMeta(clip))!['actual'], 1);
  });
  test('delete isolates clip and rolls back failed removal', () async {
    final other = File('${dir.path}/11.mp4')..writeAsStringSync('other');
    await persist(other, {'actual': 2});
    await persist(clip, {'actual': 1});
    await expectLater(
      deleteClip(clip, removeMovie: (_) => throw const FileSystemException()),
      throwsA(isA<FileSystemException>()),
    );
    expect(clip.readAsStringSync(), 'movie');
    expect((await readMeta(clip))!['actual'], 1);
    await deleteClip(clip);
    expect(clip.existsSync(), isFalse);
    expect(metadata(clip).existsSync(), isFalse);
    expect(other.readAsStringSync(), 'other');
    expect((await readMeta(other))!['actual'], 2);
  });

  test('quarantine invalid object without changing movie', () async {
    await persist(clip, {});
    var warnings = 0;
    expect(await loadMeasurement(clip, () => warnings++), isNull);
    expect(warnings, 1);
    expect(clip.readAsStringSync(), 'movie');
    expect(metadata(clip).existsSync(), isFalse);
  });
  test('recover interrupted deletion before and after commit', () async {
    await persist(clip, {'actual': 1});
    final staged = File('${metadata(clip).path}.deleting');
    metadata(clip).renameSync(staged.path);
    recoverDeletion(clip);
    expect((await readMeta(clip))!['actual'], 1);
    metadata(clip).renameSync(staged.path);
    clip.deleteSync();
    recoverDeletion(clip);
    expect(staged.existsSync(), isFalse);
  });

  test('late label save cannot recreate deleted metadata', () async {
    await deleteClip(clip);
    await expectLater(
      saveLabels(clip, {}, {'actual': '1'}),
      throwsA(isA<FileSystemException>()),
    );
    expect(metadata(clip).existsSync(), isFalse);
  });
}
