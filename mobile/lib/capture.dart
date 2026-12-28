import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Capture extends StatefulWidget {
  const Capture({
    required this.hint,
    required this.failure,
    required this.denied,
    super.key,
  });
  final String hint, failure, denied;
  @override
  State<Capture> createState() => _CaptureState();
}

class _CaptureState extends State<Capture> with WidgetsBindingObserver {
  CameraController? camera;
  Timer? timer;
  String? error;
  bool working = true;
  int elapsed = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initialize();
  }

  Future<void> initialize() async {
    try {
      final devices = await availableCameras();
      if (!mounted) return;
      final back = devices.firstWhere(
        (d) => d.lensDirection == CameraLensDirection.back,
      );
      final c = CameraController(
        back,
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      camera = c;
      await c.initialize();
      if (!mounted) return;
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (mounted) setState(() => working = false);
    } catch (e) {
      fail(e);
    }
  }

  void fail(Object e) {
    timer?.cancel();
    if (mounted)
      setState(() {
        error = e is CameraException && e.code.contains('AccessDenied')
            ? widget.denied
            : widget.failure;
        working = false;
      });
  }

  Future<void> toggle() async {
    final c = camera;
    if (c == null || working || !mounted) return;
    setState(() => working = true);
    try {
      if (c.value.isRecordingVideo) {
        timer?.cancel();
        final movie = await c.stopVideoRecording().timeout(
          const Duration(seconds: 12),
        );
        if (mounted) Navigator.pop(context, movie.path);
        return;
      }
      await c.startVideoRecording().timeout(const Duration(seconds: 12));
      if (!mounted) return;
      setState(() => working = false);
      // Leave a margin for the encoder before the 60 second import limit.
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => elapsed = t.tick);
        if (elapsed >= 58) toggle();
      });
    } catch (e) {
      fail(e);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        mounted &&
        camera?.value.isInitialized == true &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = camera;
    final recording = c?.value.isRecordingVideo == true;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                const BackButton(),
                Expanded(child: Text(widget.hint, textAlign: TextAlign.center)),
                const SizedBox(width: 32),
              ],
            ),
            Expanded(
              child: Center(
                child: error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(error!, textAlign: TextAlign.center),
                      )
                    : c == null || !c.value.isInitialized
                    ? const CircularProgressIndicator()
                    : Stack(
                        alignment: Alignment.center,
                        children: [
                          CameraPreview(c),
                          Positioned.fill(
                            child: Align(
                              alignment: const Alignment(0, .46),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xffcbfa76),
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            Text('00:${elapsed.toString().padLeft(2, "0")} / 00:58'),
            SizedBox(
              height: 100,
              child: Center(
                child: working
                    ? const CircularProgressIndicator()
                    : IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.red,
                        ),
                        iconSize: 52,
                        onPressed: error == null ? toggle : null,
                        icon: Icon(
                          recording ? Icons.stop : Icons.fiber_manual_record,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
