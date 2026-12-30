import 'dart:io';
import 'package:fairway/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

class BrokenPreferences extends FieldSettings {
  int attempts = 0;
  @override
  Future<void> write() async {
    attempts++;
    throw const FileSystemException();
  }
}

class PausedVideo extends VideoPlayerController {
  PausedVideo(File f) : super.file(f) {
    value = value.copyWith(isInitialized: true, size: const Size(360, 640));
  }
  @override
  Future<void> pause() async {}
  @override
  Future<void> initialize() async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setPlaybackSpeed(double speed) async {}
  @override
  Future<void> seekTo(Duration position) async {}
  @override
  Future<void> play() async {
    value = value.copyWith(isPlaying: true);
  }
}

Future<void> settleIO(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 80 && target.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
  expect(target, findsWidgets);
}

void main() {
  late Directory dir;
  late File movie;
  late BrokenPreferences prefs;
  setUp(() {
    dir = Directory.systemTemp.createTempSync();
    movie = File('${dir.path}/1.mp4')..writeAsStringSync('old');
    prefs = BrokenPreferences();
  });
  tearDown(() => dir.deleteSync(recursive: true));
  Future<dynamic> screen(
    WidgetTester tester, {
    Future<String> Function(File)? reader,
    String input = "incoming",
    File? fixture,
  }) async {
    for (final channel in [
      'xyz.luan/audioplayers.global/events',
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers',
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(channel),
        (call) async {
          if (call.method == 'create') {
            tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
              MethodChannel(
                "xyz.luan/audioplayers/events/${call.arguments['playerId']}",
              ),
              (call) async => null,
            );
          }
          return null;
        },
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Practice(
          settings: prefs,
          library: dir,
          createPlayer: PausedVideo.new,
          clock: () => DateTime.fromMillisecondsSinceEpoch(1),
          readLabels: reader,
          selectClip: (_) async => XFile(
            fixture?.path ??
                (File('${dir.path}/source')..writeAsStringSync(input)).path,
          ),
        ),
      ),
    );
    return tester.state(find.byType(Practice));
  }

  testWidgets('empty capture is never listed or reported as saved', (
    tester,
  ) async {
    final state = await screen(tester, input: '');
    await tester.runAsync(() async {
      await state.record();
    });
    await tester.pump();
    expect(state.error, 31);
    expect(find.textContaining('原片已保存'), findsNothing);
    expect(
      dir.listSync().where((f) => f.uri.pathSegments.last.startsWith('2.mp4')),
      isEmpty,
    );
    expect(movie.readAsStringSync(), 'old');
  });
  testWidgets('four locales retain the recording after annotation failure', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = await screen(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      Directory('${call.arguments}.json.tmp').createSync();
      return {'rows': []};
    });
    await tester.runAsync(() async {
      await state.record();
    });
    expect(state.error, 31);
    for (var i = 0; i < 4; i++) {
      state.update(() {
        prefs.lang = i;
      });
      await tester.pump();
      expect(find.textContaining(originalSaved.split('|')[i]), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    expect(File('${dir.path}/2.mp4').readAsStringSync(), 'incoming');
  });
  for (final code in ['multiple', 'bad']) {
    testWidgets('camera original survives $code and history retry', (
      tester,
    ) async {
      final state = await screen(tester);
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
        call,
      ) async {
        calls.add(call.method);
        expect(
          File(call.arguments as String).uri,
          File('${dir.path}/2.mp4').uri,
        );
        throw PlatformException(code: code);
      });
      await tester.runAsync(() async {
        await state.record();
      });
      await tester.pump();
      final copy = File('${dir.path}/2.mp4');
      expect(copy.readAsStringSync(), 'incoming');
      expect(metadata(copy).existsSync(), isFalse);
      expect(state.busy, isFalse);
      expect(state.running, isFalse);
      expect(find.textContaining('原片已保存'), findsOneWidget);
      // Recreate the app state with only the on-disk library.
      await tester.pumpWidget(const SizedBox());
      final reopened = await screen(tester);
      reopened.history();
      await settleIO(tester, find.byIcon(Icons.delete_outline));
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
      await tester.tap(find.byType(ListTile).first);
      await tester.pump();
      await settleIO(tester, find.textContaining('原片已保存'));
      expect(calls, ['analyze', 'session']);
      expect(copy.readAsStringSync(), 'incoming');
    });
  }
  testWidgets('recording opens from history after failed analysis', (
    tester,
  ) async {
    final state = await screen(tester);
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      calls.add(call.method);
      if (call.method == 'analyze') throw PlatformException(code: 'bad');
      return {'device': 'retry', 'rows': [], 'fps': 60, 'glare': 0.0};
    });
    await tester.tap(find.byIcon(Icons.videocam_outlined));
    await settleIO(tester, find.textContaining(originalSaved.split('|').first));
    final copy = File('${dir.path}/2.mp4');
    expect(copy.readAsStringSync(), 'incoming');
    expect(metadata(copy).existsSync(), isFalse);
    await tester.tap(find.byIcon(Icons.history));
    await settleIO(tester, find.byIcon(Icons.delete_outline));
    await tester.tap(find.byType(ListTile).first);
    await settleIO(tester, find.byIcon(Icons.pause));
    expect(calls, ['analyze', 'session']);
    expect(state.error, isNull);
    expect(state.video.value.isPlaying, isTrue);
    expect(
      FileSystemEntity.identicalSync(state.active.path, copy.path),
      isTrue,
    );
    expect(metadata(copy).existsSync(), isTrue);
    expect(copy.readAsStringSync(), 'incoming');
  });
  testWidgets('100 same-clock captures survive analysis errors byte for byte', (
    tester,
  ) async {
    final fixture = File('assets/straight.mp4');
    final state = await screen(tester, fixture: fixture);
    var calls = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      calls++;
      throw PlatformException(code: 'bad');
    });
    await tester.runAsync(() async {
      for (var i = 0; i < 100; i++) {
        await state.record();
      }
    });
    await tester.pump();
    expect(calls, 100);
    expect(dir.listSync(), hasLength(101));
    expect(movie.readAsStringSync(), 'old');
    final bytes = fixture.readAsBytesSync();
    for (var id = 2; id <= 101; id++) {
      final copy = File('${dir.path}/$id.mp4').readAsBytesSync();
      expect(copy.length, bytes.length);
      for (var i = 0; i < bytes.length; i++) {
        if (copy[i] != bytes[i]) fail('capture $id differs at byte $i');
      }
    }
  });
  testWidgets('interrupted label write allows replay and another save', (
    tester,
  ) async {
    final first = <String, dynamic>{
      'id': 1,
      'device': 'original',
      'club': 'D',
      'hits': 1,
      'fps': 30,
      'ms': 21,
      'glare': 0.0,
      'dxPct': [2.0],
      'launchUs': [100],
      'actual': 1,
      'carryYd': 145,
    };
    await tester.runAsync(() => persist(movie, first));
    final orphan = File('${metadata(movie).path}.tmp')
      ..writeAsStringSync('partial');
    final state = await screen(tester);
    var analyses = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      expect(call.method, 'session');
      analyses++;
      return {'device': 'new', 'rows': [], 'fps': 60, 'glare': 0.0};
    });
    await tester.runAsync(() async {
      await state.folder;
      await state.load(saved: movie);
      expect(state.error, isNull);
      expect(state.video.value.isPlaying, isTrue);
      final stored = (await readMeta(movie))!;
      expect(stored['replay']['device'], 'new');
      expect({...stored}..remove('replay'), first);
      await saveLabels(movie, stored, {'actual': '2'});
      await state.load(saved: movie);
      expect(state.error, isNull);
      expect(state.info['actual'], 2);
      expect(state.info['carryYd'], 145);
      expect(state.info['ms'], 21);
      expect(analyses, 2);
      expect(orphan.readAsStringSync(), 'partial');
      expect(movie.readAsStringSync(), 'old');
    });
  });
  test(
    'concurrent edits preserve both changes and original measurement',
    () async {
      final original = <String, dynamic>{'ms': 42, 'actual': 1, 'carryYd': 100};
      await persist(movie, original);
      await Future.wait([
        saveLabels(movie, original, {'actual': '2'}),
        saveLabels(movie, original, {'carryYd': '150'}),
      ]);
      expect(await readMeta(movie), {'ms': 42, 'actual': 2, 'carryYd': 150});
      expect(original['actual'], 1);
    },
  );
  test(
    'empty and conflicting imports never replace a published movie',
    () async {
      final staged = await reserveClip(
        dir,
        DateTime.fromMillisecondsSinceEpoch(2),
      );
      expect(() => publishClip(staged), throwsA(isA<FileSystemException>()));
      staged.writeAsStringSync('incoming');
      final other = File('${dir.path}/2.mp4')..writeAsStringSync('existing');
      expect(() => publishClip(staged), throwsA(isA<FileSystemException>()));
      expect(other.readAsStringSync(), 'existing');
    },
  );
  testWidgets('interrupted import stays out of history', (tester) async {
    final state = await screen(tester);
    await tester.runAsync(() async {
      final staged = await reserveClip(
        dir,
        DateTime.fromMillisecondsSinceEpoch(2),
      );
      staged.writeAsStringSync('partial');
      await reserveClip(dir, DateTime.fromMillisecondsSinceEpoch(3));
    });
    state.history();
    await settleIO(tester, find.byIcon(Icons.delete_outline));
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
  });

  testWidgets('fixed clock import collision protects existing files', (
    tester,
  ) async {
    final state = await screen(tester);
    final originals = [
      '1.mp4.json',
      '2.mp4.json',
      '3.mp4.json.tmp',
      '4.mp4.json.deleting',
      '5.mp4.json.invalid-1',
    ];
    for (final name in originals) {
      File('${dir.path}/$name').writeAsStringSync(name);
    }

    String? analyzed;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      analyzed = call.arguments as String;
      throw PlatformException(code: 'bad');
    });
    await tester.runAsync(() async {
      await state.load(source: ImageSource.gallery);
    });
    expect(analyzed, endsWith('/6.mp4'));
    expect(File(analyzed!).existsSync(), isFalse);
    expect(movie.readAsStringSync(), 'old');
    for (final name in originals) {
      expect(File('${dir.path}/$name').readAsStringSync(), name);
    }
  });
  testWidgets('conflicting annotations do not block history', (tester) async {
    final state = await screen(tester);
    metadata(movie).writeAsStringSync('original');
    File('${metadata(movie).path}.deleting').writeAsStringSync('conflict');
    File('${dir.path}/2.mp4').createSync();
    state.history();
    await settleIO(tester, find.byIcon(Icons.delete_outline));
    expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
    expect(metadata(movie).readAsStringSync(), 'original');
  });
  test(
    'invalid manual labels are isolated and missing legacy labels are accepted',
    () async {
      expect(await loadMeasurement(movie, () => fail('legacy')), isNull);
      final valid = <String, dynamic>{
        'id': 1,
        'device': 'device',
        'club': 'D',
        'hits': 0,
        'fps': 30,
        'ms': 0,
        'glare': 0,
        'dxPct': [],
        'launchUs': [],
      };
      for (final invalid in [
        {'actual': 1.5},
        {'actual': -1},
        {'carryYd': 601},
        {'device': ' '},
        {'ms': -1},
      ]) {
        await persist(movie, {...valid, ...invalid});
        var warnings = 0;
        expect(await loadMeasurement(movie, () => warnings++), isNull);
        expect(warnings, 1);
      }
      await persist(movie, valid);
      expect(await loadMeasurement(movie, () => fail('valid')), valid);
    },
  );
  testWidgets('temporary label read error aborts replay', (tester) async {
    metadata(movie).writeAsStringSync('{"actual":2}');
    final state = await screen(
      tester,
      reader: (_) async => throw const FileSystemException('busy'),
    );
    var calls = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      calls++;
      throw PlatformException(code: 'bad');
    });
    await tester.runAsync(() async {
      await state.load(saved: movie);
    });
    await tester.pump();
    expect(calls, 0);
    expect(metadata(movie).readAsStringSync(), '{"actual":2}');
    expect(find.textContaining('無法讀取標註'), findsOneWidget);
  });
  for (var lang = 0; lang < 4; lang++) {
    testWidgets('delete warning and failure locale $lang', (tester) async {
      prefs.lang = lang;
      final state = await screen(tester);
      metadata(movie).writeAsStringSync('labels');
      Directory('${metadata(movie).path}.deleting').createSync();
      state.history();
      await settleIO(tester, find.byIcon(Icons.delete_outline));
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(
        find.text(
          [
            '將刪除這部影片和它的標註，無法復原。',
            'This video and its annotations will be deleted. This cannot be undone.',
            'この動画と注釈を削除します。元に戻せません。',
            '이 동영상과 주석을 삭제합니다. 되돌릴 수 없습니다.',
          ][lang],
        ),
        findsOneWidget,
      );
      await tester.tap(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextButton),
            )
            .last,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(
        find.text(
          [
            '刪除失敗，影片與標註都還在',
            'Deletion failed. The video and annotations are still here.',
            '削除に失敗しました。動画と注釈は残っています。',
            '삭제에 실패했습니다. 동영상과 주석이 남아 있습니다.',
          ][lang],
        ),
        findsOneWidget,
      );
      expect(movie.existsSync(), isTrue);
      expect(metadata(movie).readAsStringSync(), 'labels');
    });
  }
  testWidgets(
    'failed labels survive tab change and retry despite preference error',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final state = await screen(tester);
      state.active = movie;
      state.video = PausedVideo(movie);
      final obstacle = Directory('${metadata(movie).path}.tmp')..createSync();
      await tester.tap(find.byIcon(Icons.dashboard_outlined));
      final analysis = find.byIcon(Icons.timeline);
      await settleIO(tester, analysis);
      await tester.tap(analysis);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      final input = find.byKey(const ValueKey('actual'));
      await tester.enterText(input, '2');
      await tester.ensureVisible(find.text('儲存'));
      await tester.pump();
      await tester.tap(find.text('儲存'));
      await settleIO(tester, find.text(tr(0, writeError)));
      expect(input, findsOneWidget);
      await tester.tap(find.byIcon(Icons.bar_chart));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.tap(analysis);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: input, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        '2',
      );
      obstacle.deleteSync();
      await tester.ensureVisible(find.text('儲存'));
      await tester.pump();
      await tester.tap(find.text('儲存'));
      for (var i = 0; i < 60 && prefs.attempts == 0; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(prefs.attempts, 1);
      expect(metadata(movie).readAsStringSync(), contains('"actual":2'));
      expect(state.info['actual'], 2);
    },
  );
}
