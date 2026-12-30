part of 'main.dart';

class PairReview extends StatefulWidget {
  final VideoPlayerController first;
  final File other;
  final int a, b, lang;
  const PairReview(
    this.first,
    this.other,
    this.a,
    this.b,
    this.lang, {
    super.key,
  });
  @override
  State<PairReview> createState() => _PairReviewState();
}

class _PairReviewState extends State<PairReview> {
  late final VideoPlayerController second = VideoPlayerController.file(
    widget.other,
    videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
  );
  late final Duration original;
  bool ready = false, failed = false, seeking = false;
  double? queued;
  double offset = 0, lo = 0, hi = 0;
  @override
  void initState() {
    super.initState();
    original = widget.first.value.position;
    prepare();
  }

  Future<void> prepare() async {
    try {
      await second.initialize();
      await second.setVolume(0);
      lo = -min(3000000, min(widget.a, widget.b)).toDouble();
      hi = min(
        5000000,
        min(
          widget.first.value.duration.inMicroseconds - widget.a,
          second.value.duration.inMicroseconds - widget.b,
        ),
      ).toDouble();
      if (hi <= lo || hi < 0) throw StateError('No overlap');
      if (!mounted) return;
      await move(0);
      if (mounted) setState(() => ready = true);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> move(double delta) async {
    if (!mounted) return;
    if (seeking) {
      queued = delta;
      return;
    }
    seeking = true;
    try {
      await Future.wait([
        widget.first.seekTo(Duration(microseconds: widget.a + delta.round())),
        second.seekTo(Duration(microseconds: widget.b + delta.round())),
      ]);
      if (mounted) setState(() => offset = delta);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      seeking = false;
      final next = queued;
      queued = null;
      if (next != null && !failed) await move(next);
    }
  }

  @override
  void dispose() {
    second.dispose();
    widget.first.seekTo(original);
    super.dispose();
  }

  Widget pane(VideoPlayerController c) => Expanded(
    child: Center(
      child: AspectRatio(
        aspectRatio: c.value.aspectRatio,
        child: VideoPlayer(c),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr(widget.lang, '同步比較|Compare swings|同期比較|동기 비교')),
    ),
    body: SafeArea(
      child: failed
          ? Center(child: Text(tr(widget.lang, unknown)))
          : !ready
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: Row(children: [pane(widget.first), pane(second)]),
                ),
                Text('${(offset / 1000).round()} ms'),
                Slider(min: lo, max: hi, value: offset, onChanged: move),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => move(max(lo, offset - 16667)),
                    ),
                    TextButton(
                      onPressed: () => move(0),
                      child: const Text('0 ms'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => move(min(hi, offset + 16667)),
                    ),
                  ],
                ),
              ],
            ),
    ),
  );
}
