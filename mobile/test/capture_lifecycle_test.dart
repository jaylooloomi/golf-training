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
    value = value.copyWith(
      isInitialized: true,
      previewSize: const Size(360, 640),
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

void main() {
  for (final seconds in [13, 25, 1]) {
    testWidgets('capture releases delayed start at ${seconds}s', (
      tester,
    ) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final camera = SlowCamera();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        bridge,
        (call) async => call.method == 'safe' ? true : <int>[],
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
                    lang: 0,
                    backlight: false,
                    autoStart: true,
                    failure: 'failed',
                    denied: 'denied',
                    devices: () async => [back],
                    createController: (_, _) => camera,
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
      await tester.pump();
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
