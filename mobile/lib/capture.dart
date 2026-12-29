part of 'main.dart';

class Capture extends StatefulWidget {
  const Capture({
    required this.hint,
    required this.lang,
    required this.backlight,
    required this.autoStart,
    required this.failure,
    required this.denied,
    super.key,
  });
  final int lang;
  final bool backlight, autoStart;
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
  int? fps;
  List<int> rates = [];
  bool locked = false;
  double ev = 0, minEv = 0, maxEv = 0;
  String text(String s) => tr(widget.lang, s);
  void message(String s) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> exposure(double value) async {
    try {
      final adjusted = await camera!.setExposureOffset(
        value.clamp(minEv, maxEv).toDouble(),
      );
      if (mounted) setState(() => ev = adjusted);
    } catch (_) {
      message(text(unknown));
    }
  }

  Future<void> lock() async {
    final c = camera!;
    try {
      if (!locked) {
        if (c.value.focusPointSupported)
          await c.setFocusPoint(const Offset(.5, .73));
        if (c.value.exposurePointSupported)
          await c.setExposurePoint(const Offset(.5, .73));
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      if (!mounted) return;
      await c.setFocusMode(locked ? FocusMode.auto : FocusMode.locked);
      await c.setExposureMode(locked ? ExposureMode.auto : ExposureMode.locked);
      if (mounted) setState(() => locked = !locked);
    } catch (_) {
      try {
        await c.setFocusMode(FocusMode.auto);
        await c.setExposureMode(ExposureMode.auto);
      } catch (_) {}
      if (mounted) setState(() => locked = false);
      message(text(unknown));
    }
  }

  Future<void> changeRate(int n) async {
    final old = camera;
    setState(() {
      fps = n == 0 ? null : n;
      working = true;
      locked = false;
      camera = null;
      ev = minEv = maxEv = 0;
    });
    await old?.dispose();
    if (mounted) await initialize();
  }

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
        fps: fps,
      );
      camera = c;
      await c.initialize();
      if (!mounted) return;
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      try {
        rates = await bridge.invokeListMethod<int>('rates', back.name) ?? [];
        minEv = await c.getMinExposureOffset();
        maxEv = await c.getMaxExposureOffset();
        if (c.value.exposurePointSupported)
          await c.setExposurePoint(const Offset(.5, .73));
        if (c.value.focusPointSupported)
          await c.setFocusPoint(const Offset(.5, .73));
        if (widget.backlight && minEv < 0) await exposure(-1);
      } catch (_) {}
      if (!mounted) return;
      setState(() => working = false);
      if (widget.autoStart) await toggle();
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

  Future<void> toggle({bool repeat = false}) async {
    final c = camera;
    if (c == null || working || !mounted) return;
    setState(() => working = true);
    try {
      if (c.value.isRecordingVideo) {
        timer?.cancel();
        final movie = await c.stopVideoRecording().timeout(
          const Duration(seconds: 12),
        );
        if (mounted) Navigator.pop(context, (path: movie.path, repeat: repeat));
        return;
      }
      if (await bridge.invokeMethod<bool>('safe') != true) {
        if (mounted)
          setState(() {
            error = text(safety);
            working = false;
          });
        return;
      }
      if (!mounted) return;
      await c.startVideoRecording().timeout(const Duration(seconds: 12));
      if (!mounted) return;
      setState(() => working = false);
      // Leave a margin for the encoder before the 60 second import limit.
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => elapsed = t.tick);
        if (elapsed >= 58) {
          timer?.cancel();
          toggle(repeat: true);
        } else if (elapsed % 10 == 0)
          checkSafety();
      });
    } catch (e) {
      fail(e);
    }
  }

  Future<void> checkSafety() async {
    try {
      final safe = await bridge.invokeMethod<bool>('safe');
      if (mounted && safe == false && camera?.value.isRecordingVideo == true) {
        message(text(safety));
        await toggle();
      }
    } catch (_) {}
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
            if (error == null && c != null && c.value.isInitialized)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PopupMenuButton<int>(
                    enabled: !recording && !working,
                    onSelected: changeRate,
                    itemBuilder: (_) => [
                      for (final r in [0, ...rates])
                        PopupMenuItem(
                          value: r,
                          child: Text(r == 0 ? 'Auto' : '$r fps'),
                        ),
                    ],
                    child: SizedBox(
                      width: 66,
                      height: 48,
                      child: Center(
                        child: Text(fps == null ? 'Auto' : '$fps fps'),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: working ? null : lock,
                    icon: Icon(locked ? Icons.lock : Icons.center_focus_strong),
                  ),
                  IconButton(
                    onPressed: locked || working || ev <= minEv
                        ? null
                        : () => exposure(ev - .5),
                    icon: const Icon(Icons.remove),
                  ),
                  Text('${ev.toStringAsFixed(1)} EV'),
                  IconButton(
                    onPressed: locked || working || ev >= maxEv
                        ? null
                        : () => exposure(ev + .5),
                    icon: const Icon(Icons.add),
                  ),
                ],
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
