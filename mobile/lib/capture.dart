part of 'main.dart';

class Capture extends StatefulWidget {
  const Capture({
    required this.hint,
    required this.lang,
    required this.backlight,
    required this.autoStart,
    this.continuous = false,
    required this.failure,
    required this.denied,
    this.devices = availableCameras,
    this.createController,
    super.key,
  });
  final Future<List<CameraDescription>> Function() devices;
  final CameraController Function(CameraDescription, int?)? createController;
  final int lang;
  final bool backlight, autoStart, continuous;
  final String hint, failure, denied;
  @override
  State<Capture> createState() => _CaptureState();
}

class _CaptureState extends State<Capture> with WidgetsBindingObserver {
  CameraController? camera;
  Timer? timer;
  CaptureAttempt attempt = CaptureAttempt();
  bool automatic = false, adjusting = false, leaving = false;
  Completer<void>? permissionPause;
  bool get foreground =>
      mounted &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;
  bool valid(CameraController c) =>
      foreground && identical(camera, c) && !attempt.cancelled;

  final released = Expando<bool>();
  Future<void> release(CameraController c, {bool stop = false}) async {
    final alreadyReleased = released[c] == true;
    released[c] = true;
    if (stop && c.value.isRecordingVideo) {
      try {
        await c.stopVideoRecording().timeout(CaptureAttempt.limit);
      } catch (_) {}
    }
    if (alreadyReleased) return;
    try {
      await c.dispose().timeout(CaptureAttempt.limit);
    } catch (_) {
      if (mounted) message(widget.failure);
    }
  }

  Future<void> retry() async {
    if (!foreground || working) return;
    leaving = false;
    setState(() {
      working = true;
      error = null;
      locked = false;
      elapsed = 0;
    });
    await attempt.cleanupDone;
    if (!foreground) return;
    attempt = CaptureAttempt();
    initialize();
  }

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
    final c = camera;
    if (c == null || adjusting) return;
    setState(() => adjusting = true);
    try {
      final adjusted = await c.setExposureOffset(
        value.clamp(minEv, maxEv).toDouble(),
      );
      if (valid(c)) setState(() => ev = adjusted);
    } catch (_) {
      message(text(unknown));
    } finally {
      if (mounted) setState(() => adjusting = false);
    }
  }

  Future<void> lock() async {
    final c = camera;
    if (c == null || adjusting || working) return;
    setState(() => adjusting = true);
    try {
      if (!locked) {
        if (c.value.focusPointSupported)
          await c.setFocusPoint(const Offset(.5, .73));
        if (c.value.exposurePointSupported)
          await c.setExposurePoint(const Offset(.5, .73));
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      if (!valid(c)) return;
      await c.setFocusMode(locked ? FocusMode.auto : FocusMode.locked);
      await c.setExposureMode(locked ? ExposureMode.auto : ExposureMode.locked);
      if (valid(c)) setState(() => locked = !locked);
    } catch (_) {
      if (!valid(c)) return;
      try {
        await c.setFocusMode(FocusMode.auto);
        await c.setExposureMode(ExposureMode.auto);
      } catch (_) {}
      if (valid(c)) setState(() => locked = false);
      message(text(unknown));
    } finally {
      if (mounted) setState(() => adjusting = false);
    }
  }

  Future<void> changeRate(int n) async {
    if (working || adjusting) return;
    final old = camera;
    setState(() {
      fps = n == 0 ? null : n;
      working = true;
      locked = false;
      camera = null;
      ev = minEv = maxEv = 0;
    });
    try {
      await old?.dispose().timeout(CaptureAttempt.limit);
      if (foreground) await initialize();
    } catch (e) {
      fail(e);
    }
  }

  @override
  void initState() {
    super.initState();
    automatic = widget.autoStart;
    WidgetsBinding.instance.addObserver(this);
    initialize();
  }

  Future<void> initialize() async {
    try {
      final devices = await widget.devices();
      if (!foreground || attempt.cancelled) return;
      final back = devices.firstWhere(
        (d) => d.lensDirection == CameraLensDirection.back,
      );
      final c =
          widget.createController?.call(back, fps) ??
          CameraController(
            back,
            widget.continuous
                ? ResolutionPreset.high
                : ResolutionPreset.veryHigh,
            enableAudio: false,
            fps: fps,
          );
      camera = c;
      await c.initialize();
      await permissionPause?.future;
      if (!valid(c)) return;
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (!valid(c)) return;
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
      if (!valid(c)) return;
      setState(() => working = false);
      if (automatic) {
        automatic = false;
        await toggle();
      }
    } catch (e) {
      fail(e);
    }
  }

  void fail(Object e) {
    stopping = false;
    timer?.cancel();
    final c = camera;
    camera = null;
    automatic = false;
    attempt.cancel();
    if (c != null && !attempt.starting) unawaited(release(c, stop: true));
    if (mounted)
      setState(() {
        error = e is CameraException && e.code.contains('AccessDenied')
            ? widget.denied
            : widget.failure;
        working = false;
      });
  }

  bool stopping = false;
  Future<void> toggle({bool background = false, bool repeat = false}) async {
    final c = camera;
    if (c == null || working || (!background && !valid(c))) return;
    final current = attempt;
    setState(() => working = true);
    try {
      if (c.value.isRecordingVideo) {
        timer?.cancel();
        stopping = true;
        final movie = await current.stop(c.stopVideoRecording(), () async {
          if (camera == c) {
            camera = null;
            await release(c);
          }
        });
        if (valid(c) ||
            (widget.continuous &&
                mounted &&
                identical(c, camera) &&
                !current.cancelled)) {
          leaving = true;
          Navigator.pop(context, (path: movie.path, repeat: repeat));
        }
        return;
      }
      final started = await current.start(
        bridge
            .invokeMethod<bool>('safe')
            .timeout(CaptureAttempt.limit)
            .then((v) => v == true),
        () => valid(c),
        () => c.startVideoRecording(enablePersistentRecording: false),
        () => release(c, stop: true),
      );
      if (!valid(c)) return;
      if (!started) {
        fail(StateError('unsafe'));
        if (mounted) setState(() => error = text(safety));
        return;
      }
      setState(() => working = false);
      if (widget.continuous) unawaited(keepAwake(true));
      // Leave a margin for the encoder before the clip duration limit.
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => elapsed = t.tick);
        if (elapsed >= (widget.continuous ? 3598 : 58)) {
          timer?.cancel();
          toggle(repeat: !widget.continuous);
        } else if (elapsed % 10 == 0)
          checkSafety();
      });
    } catch (e) {
      if (!identical(current, attempt) || !mounted) return;
      if (current.cancelled && camera == c) {
        // Late completion owns stop/dispose. Bound the wait if native never replies.
        camera = null;
      }
      fail(e);
    }
  }

  Future<void> keepAwake(bool on) async {
    try {
      await bridge.invokeMethod<void>('awake', on);
    } on PlatformException {
    } on MissingPluginException {}
  }

  bool checkingSafety = false;
  Future<void> checkSafety() async {
    if (checkingSafety) return;
    checkingSafety = true;
    final c = camera;
    try {
      final safe = await bridge
          .invokeMethod<bool>('safe')
          .timeout(CaptureAttempt.limit, onTimeout: () => null);
      if (c != null && valid(c) && safe != true && c.value.isRecordingVideo) {
        message(
          text(
            safe == false
                ? safety
                : '安全檢查逾時，停止錄影|Safety check timed out. Stopping recording.|安全確認がタイムアウトしたため録画を停止します|안전 확인 시간이 초과되어 녹화를 중지합니다',
          ),
        );
        await toggle();
      }
    } catch (_) {
    } finally {
      checkingSafety = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android's permission sheet can briefly interrupt manual initialization.
    if (state == AppLifecycleState.inactive &&
        !widget.autoStart &&
        working &&
        camera?.value.isInitialized == false) {
      permissionPause ??= Completer<void>();
      return;
    }
    permissionPause?.complete();
    permissionPause = null;
    if (state == AppLifecycleState.resumed || !mounted || leaving) return;
    if (widget.continuous &&
        (stopping || (!working && camera?.value.isRecordingVideo == true))) {
      if (!stopping) unawaited(toggle(background: true));
      return;
    }
    leaving = true;
    automatic = false;

    attempt.cancel();
    timer?.cancel();
    final c = camera;
    camera = null;
    if (c != null && !attempt.starting) unawaited(release(c, stop: true));
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    } else {
      fail(StateError('background'));
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    permissionPause?.complete();
    attempt.cancel();
    final c = camera;
    if (c != null && !attempt.starting) unawaited(release(c, stop: true));
    if (widget.continuous) unawaited(keepAwake(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = camera;
    final recording = c?.value.isRecordingVideo == true;
    return PopScope(
      canPop: !widget.continuous || !recording,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !working) unawaited(toggle());
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  const BackButton(),
                  Expanded(
                    child: Text(widget.hint, textAlign: TextAlign.center),
                  ),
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
                      enabled: !recording && !working && !adjusting,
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
                      onPressed: working || adjusting ? null : lock,
                      icon: Icon(
                        locked ? Icons.lock : Icons.center_focus_strong,
                      ),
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
              Text(
                '${(elapsed ~/ 60).toString().padLeft(2, "0")}:${(elapsed % 60).toString().padLeft(2, "0")} / ${widget.continuous ? "59:58" : "00:58"}',
              ),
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
                          onPressed: error == null ? toggle : retry,
                          icon: Icon(
                            error != null
                                ? Icons.refresh
                                : recording
                                ? Icons.stop
                                : Icons.fiber_manual_record,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CaptureAttempt {
  static const limit = Duration(seconds: 12);
  Future<void> cleanupDone = Future.value();
  bool cancelled = false, starting = false;
  void cancel() => cancelled = true;

  Future<bool> start(
    Future<bool> safe,
    bool Function() valid,
    Future<void> Function() begin,
    Future<void> Function() cleanup,
  ) async {
    if (!await safe || cancelled || !valid()) return false;
    starting = true;
    // The pending start owns cleanup until native recording state is known.
    // A timeout only detaches the UI. Keep listening for late success.
    final pending = Future<void>.sync(begin);
    try {
      await pending.timeout(limit);
    } on TimeoutException {
      cancel();
      cleanupDone = _finishLate(pending, cleanup);
      rethrow;
    } catch (_) {
      starting = false;
      if (cancelled) await cleanup();
      rethrow;
    }
    starting = false;
    if (cancelled || !valid()) {
      await cleanup();
      return false;
    }
    return true;
  }

  Future<void> _finishLate(
    Future<void> pending,
    Future<void> Function() cleanup,
  ) async {
    try {
      // Bound resource retention if the platform channel never answers.
      await pending.timeout(
        const Duration(seconds: 18),
        onTimeout: () {
          // Even after forced teardown, retain a listener for a stale success.
          unawaited(pending.then((_) => cleanup(), onError: (Object _) {}));
        },
      );
    } catch (_) {
      // A failed start also owns the controller.
    } finally {
      starting = false;
      await cleanup();
    }
  }

  Future<T> stop<T>(Future<T> pending, Future<void> Function() release) async {
    try {
      return await pending.timeout(limit);
    } on TimeoutException {
      cancel();
      await release();
      rethrow;
    }
  }
}
