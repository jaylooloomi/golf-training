import 'dart:async';
import 'package:camera/camera.dart';
import 'package:fairway/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const back = CameraDescription(
  name: 'test',
  lensDirection: CameraLensDirection.back,
  sensorOrientation: 90,
);

class SlowCamera extends CameraController {
  SlowCamera() : super(back, ResolutionPreset.medium);
  final pending = Completer<void>();
  final events = <String>[];
  @override
  Future<void> initialize() async {
    value = const CameraValue(
      description: back,
      isInitialized: true,
      isRecordingVideo: false,
      isTakingPicture: false,
      isStreamingImages: false,
      isRecordingPaused: false,
      flashMode: FlashMode.auto,
      exposureMode: ExposureMode.auto,
      focusMode: FocusMode.auto,
      exposurePointSupported: false,
      focusPointSupported: false,
      deviceOrientation: DeviceOrientation.portraitUp,
      recordingOrientation: DeviceOrientation.portraitUp,
      previewSize: Size(360, 640),
    );
  }

  @override
  Future<void> lockCaptureOrientation([DeviceOrientation? orientation]) async {}
  @override
  Future<double> getMinExposureOffset() async => 0;
  @override
  Future<double> getMaxExposureOffset() async => 0;
  @override
  Widget buildPreview() => const SizedBox();
  @override
  Future<void> startVideoRecording({
    dynamic onAvailable,
    bool enablePersistentRecording = true,
  }) async {
    events.add('start');
    await pending.future;
    value = value.copyWith(isRecordingVideo: true);
  }

  @override
  Future<XFile> stopVideoRecording() async {
    events.add('stop');
    value = value.copyWith(isRecordingVideo: false);
    return XFile('unused');
  }

  @override
  Future<void> dispose() async {
    events.add('dispose');
    await super.dispose();
  }
}

Future<void> openCamera(
  WidgetTester tester,
  SlowCamera camera,
  Future<bool> Function() safety, {
  bool continuous = false,
  void Function(Object?)? returned,
  int language = 0,
}) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    bridge,
    (call) async => call.method == 'safe' ? await safety() : <int>[],
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (ctx) => TextButton(
          onPressed: () => Navigator.push(
            ctx,
            MaterialPageRoute(
              builder: (_) => Capture(
                hint: 'hint',
                lang: language,
                continuous: continuous,
                backlight: false,
                autoStart: true,
                failure: 'failed',
                denied: 'denied',
                devices: () async => [back],
                createController: (_, _) => camera,
              ),
            ),
          ).then((result) => returned?.call(result)),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

void main() {
  testWidgets('background returns long clip once', (tester) async {
    final camera = SlowCamera();
    final results = <Object?>[];
    await openCamera(
      tester,
      camera,
      () async => true,
      continuous: true,
      returned: results.add,
    );
    camera.pending.complete();
    await tester.pump();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.paused,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(results, [(path: 'unused', repeat: false)]);
    expect(camera.events, ['start', 'stop', 'dispose']);
  });
  for (int language = 0; language < 4; language++) {
    testWidgets(
      'long mode stays in one recording across 100 intervals - $language',
      (tester) async {
        final camera = SlowCamera();
        await openCamera(
          tester,
          camera,
          () async => true,
          continuous: true,
          language: language,
        );
        camera.pending.complete();
        await tester.pump();
        for (var i = 1; i <= 100; i++) {
          await tester.pump(const Duration(seconds: 30));
          expect(camera.events, ['start']);
          expect(camera.value.isRecordingVideo, isTrue);
        }
        expect(find.text('50:00 / 59:58'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.stop));
        await tester.pumpAndSettle();
        expect(camera.events, ['start', 'stop', 'dispose']);
      },
    );
  }
  testWidgets('ordinary mode retains 58 second cutoff', (tester) async {
    final camera = SlowCamera();
    await openCamera(tester, camera, () async => true);
    camera.pending.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 58));
    await tester.pumpAndSettle();
    expect(camera.events, ['start', 'stop', 'dispose']);
  });
  testWidgets('periodic safety check stops after 12 seconds without overlap', (
    tester,
  ) async {
    final camera = SlowCamera();
    final stalled = Completer<bool>();
    var checks = 0;
    await openCamera(tester, camera, () async {
      if (++checks == 1) return true;
      return stalled.future;
    });
    camera.pending.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 11));
    expect(checks, 2);
    expect(camera.events, ['start']);
    await tester.pump(const Duration(seconds: 1));
    expect(camera.events, ['start', 'stop']);
    stalled.complete(true);
    await tester.pumpAndSettle();
    expect(camera.events, ['start', 'stop', 'dispose']);
  });
  for (final seconds in [13, 25, 1]) {
    testWidgets('capture releases delayed start at ${seconds}s', (
      tester,
    ) async {
      final camera = SlowCamera();
      await openCamera(tester, camera, () async => true);
      expect(camera.events, ['start']);
      if (seconds == 1) {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      }
      await tester.pump(Duration(seconds: seconds));
      if (seconds > 12) expect(find.byIcon(Icons.refresh), findsOneWidget);
      if (seconds == 1) {
        await tester.pumpAndSettle();
      }
      camera.pending.complete();
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(camera.events, ['start', 'stop', 'dispose']);
      expect(camera.value.isRecordingVideo, isFalse);
    });
  }
}
