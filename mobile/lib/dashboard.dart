part of 'main.dart';

extension FieldViews on _PracticeState {
  String l(String text) => tr(lang, text);
  void notice(String msg) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> inspectPose() async {
    final v = video, f = active;
    if (v == null || f == null || busy) return;
    await v.pause();
    if (!mounted) return;
    final stamp = v.value.position.inMicroseconds;
    update(() => busy = true);
    try {
      final data = await bridge.invokeListMethod('pose', {
        'path': f.path,
        'us': stamp,
      });
      final map = <int, Offset>{
        for (final p in data!) p[0] as int: Offset(p[1], p[2]),
      };
      if (!mounted) return;
      update(() {
        joints = map;
        poseTime = stamp;
      });
      if (map.length < 5)
        notice(l('沒有清楚的全身入鏡|No clear full body|全身が見えません|전신을 확인할 수 없습니다'));
    } catch (_) {
      notice(l(unknown));
    } finally {
      if (mounted) update(() => busy = false);
    }
  }

  Future<void> replay(int index) async {
    final v = video;
    if (v == null || groups.isEmpty) return;
    await v.pause();
    if (!mounted) return;
    final range = window(
      groups[index].first.us,
      v.value.duration.inMicroseconds,
    );
    update(() {
      selected = index;
      points = groups[index];
      joints = {};
      endUs = null;
    });
    await v.seekTo(Duration(microseconds: range.start));
    endUs = range.end;
    await v.play();
  }

  void stopAtEnd() {
    final v = video;
    if (v != null &&
        endUs != null &&
        v.value.position.inMicroseconds >= endUs!) {
      endUs = null;
      v.pause();
    }
  }

  Future<void> openLab({int initial = 0}) async {
    if (busy) return;
    stopSession();
    await video?.pause();
    final dir = await folder;
    final entries = <Meta>[];
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.mp4')) continue;
      final item = await readMeta(f);
      if (item != null) entries.add(item);
    }
    entries.sort((a, b) => (b['id'] as int).compareTo(a['id']));
    if (!mounted) return;
    var tab = initial;
    final now = DateTime.now();
    final today = entries
        .where(
          (e) => DateUtils.isSameDay(
            now,
            DateTime.fromMillisecondsSinceEpoch(e['id']),
          ),
        )
        .toList();
    int count(Iterable<Meta> items) =>
        items.fold(0, (a, b) => a + (b['hits'] as int));
    final activeFile = active;
    final stored = activeFile != null && label == 21;
    final form = GlobalKey<FormState>();
    final values = <String, String>{};
    double speed = 55, launch = 14;
    String? filter;
    Widget tile(String title, Object? value) => ListTile(
      title: Text(title),
      trailing: Text(
        value?.toString() ?? '—',
        style: const TextStyle(color: lime),
      ),
    );
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final flight = simulate(speed, launch);
          final rows = entries
              .where((e) => filter == null || e['club'] == filter)
              .toList();
          final offsets = rows
              .expand((e) => (e['dxPct'] as List).whereType<num>())
              .map((v) => v.toDouble())
              .toList();
          final mean = offsets.isEmpty
              ? 0
              : offsets.reduce((a, b) => a + b) / offsets.length;
          final spread = offsets.length < 2
              ? null
              : sqrt(
                  offsets.fold<double>(0, (v, x) => v + pow(x - mean, 2)) /
                      (offsets.length - 1),
                );
          final reviewed = rows.where((e) => e['actual'] != null).toList();
          final names = [home, practice, analyzeTitle, stats, profile];
          final items = <Widget>[
            if (tab == 0) ...[
              tile(l('今日偵測桿數|Shots today|本日の打数|오늘 타수'), count(today)),
              tile(l(clipLabel), today.length),
              LinearProgressIndicator(
                value: (count(today) / 100).clamp(0, 1).toDouble(),
              ),
              tile(l('今日練習目標|Daily target|本日の目標|오늘 목표'), '100'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.tips_and_updates_outlined),
                  title: Text(
                    l(
                      (info['glare'] ?? 0) > .15
                          ? sunHint
                          : points.isEmpty
                          ? noHitHint
                          : steadyHint,
                    ),
                  ),
                ),
              ),
              for (final e in entries.take(5))
                ListTile(
                  title: Text(
                    '${e['club']}  ·  ${DateTime.fromMillisecondsSinceEpoch(e['id']).toString().substring(0, 16)}',
                  ),
                  trailing: Text('${e['hits']}  ↗'),
                  onTap: () => Navigator.pop(ctx, e['id'].toString()),
                ),
            ],
            if (tab == 1) ...[
              SwitchListTile(
                title: Text(l(multiple)),
                subtitle: Text(l(segmentHelp)),
                value: prefs.multi,
                onChanged: (v) => refresh(() {
                  prefs.multi = v;
                  if (!v) prefs.loop = false;
                }),
              ),
              SwitchListTile(
                title: Text(l(loopLabel)),
                subtitle: Text(l(loopHint)),
                value: prefs.loop,
                onChanged: (v) => refresh(() {
                  prefs.loop = v;
                  if (v) prefs.multi = true;
                }),
              ),
              for (final i in [0, 1, 2, 3])
                ListTile(
                  leading: Icon(
                    [
                      Icons.videocam_outlined,
                      Icons.file_open_outlined,
                      Icons.science_outlined,
                      Icons.history,
                    ][i],
                  ),
                  title: Text(t(i)),
                  onTap: () => Navigator.pop(
                    ctx,
                    ['camera', 'file', 'demo', 'history'][i],
                  ),
                ),
            ],
            if (tab == 2) ...[
              if (video == null)
                ListTile(title: Text(t(18)))
              else ...[
                tile(l(shotLabel), groups.length),
                tile('FPS', info['fps']?.toStringAsFixed(1)),
                tile(
                  l(glareLabel),
                  '${((info['glare'] ?? 0) * 100).toStringAsFixed(1)}%',
                ),
                tile(l(sampleLabel), "${info['ms']} ms"),
                tile(
                  l(sideLabel),
                  dx(points) == null
                      ? '—'
                      : '${dx(points)!.toStringAsFixed(1)}%',
                ),
                if (groups.length > 1)
                  Wrap(
                    children: [
                      for (int i = 0; i < groups.length; i++)
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, 'shot$i'),
                          child: Text(
                            '#${i + 1}  ${(groups[i].first.us / 1e6).toStringAsFixed(2)}s',
                          ),
                        ),
                    ],
                  ),
                ListTile(
                  leading: const Icon(Icons.accessibility_new),
                  title: Text(l(poseLabel)),
                  onTap: () => Navigator.pop(ctx, 'pose'),
                ),
                if (points.isNotEmpty &&
                    entries.any(
                      (e) =>
                          e['id'] != info['id'] &&
                          (e['launchUs'] as List?)?.isNotEmpty == true,
                    ))
                  ExpansionTile(
                    title: Text(
                      l(
                        '同步比較・對齊首次擊球|Compare at first impact|初打で同期比較|첫 타구 동기 비교',
                      ),
                    ),
                    children: [
                      for (final row
                          in entries
                              .where(
                                (e) =>
                                    e['id'] != info['id'] &&
                                    (e['launchUs'] as List?)?.isNotEmpty ==
                                        true,
                              )
                              .take(12))
                        ListTile(
                          title: Text(
                            "${row['club']}  ·  ${DateTime.fromMillisecondsSinceEpoch(row['id']).toString().substring(0, 19)}",
                          ),
                          onTap: () => Navigator.pop(ctx, "pair${row['id']}"),
                        ),
                    ],
                  ),
                if (stored)
                  Form(
                    key: form,
                    child: Column(
                      children: [
                        Text(l(baseline)),
                        for (final entry in {
                          'actual': reference,
                          if (groups.length == 1) ...{
                            'carryYd': carryLabel,
                            'speedMs': speedLabel,
                            'launchDeg': angleLabel,
                          },
                        }.entries)
                          TextFormField(
                            key: ValueKey(entry.key),
                            initialValue: info[entry.key]?.toString() ?? '',
                            decoration: InputDecoration(
                              labelText: l(entry.value),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onSaved: (s) => values[entry.key] = s!.trim(),
                            validator: (s) {
                              if (s == null || s.trim().isEmpty) return null;
                              final n = num.tryParse(s.trim());
                              if (n == null ||
                                  !n.isFinite ||
                                  n < 0 ||
                                  n >
                                      {
                                        'actual': 100,
                                        'carryYd': 600,
                                        'speedMs': 120,
                                        'launchDeg': 90,
                                      }[entry.key]! ||
                                  entry.key == 'actual' && n is! int)
                                return l('請檢查數值|Check value|値を確認|값 확인');
                              return null;
                            },
                          ),
                        FilledButton(
                          onPressed: () {
                            if (form.currentState!.validate()) {
                              form.currentState!.save();
                              Navigator.pop(ctx, 'save');
                            }
                          },
                          child: Text(l(save)),
                        ),
                      ],
                    ),
                  ),
              ],
              ExpansionTile(
                title: Text(l(modelLabel)),
                children: [
                  Text(
                    l(
                      '僅使用滑桿輸入與固定升阻力，非本桿量測。|Slider inputs and fixed lift/drag only. Not a measured shot.|入力値と固定空力による試算。実測ではありません。|입력값과 고정 공력 계수로 계산한 예시입니다.',
                    ),
                  ),
                  tile('m/s', speed.toStringAsFixed(1)),
                  Slider(
                    value: speed,
                    min: 10,
                    max: 95,
                    onChanged: (v) => refresh(() => speed = v),
                  ),
                  tile('°', launch.toStringAsFixed(1)),
                  Slider(
                    value: launch,
                    min: 1,
                    max: 65,
                    onChanged: (v) => refresh(() => launch = v),
                  ),
                  tile(
                    l('試算飛行距離|Simulated carry|推定キャリー|예상 캐리'),
                    '${flight.carry.toStringAsFixed(1)} yd',
                  ),
                  tile(
                    l('最高點|Apex|最高点|최고점'),
                    '${flight.apex.toStringAsFixed(1)} m',
                  ),
                  tile(
                    l('落地角|Descent|着地角|낙하각'),
                    '${flight.descent.toStringAsFixed(1)}°',
                  ),
                ],
              ),
            ],
            if (tab == 3) ...[
              Wrap(
                spacing: 6,
                children: [
                  for (final club
                      in entries.map((e) => e['club'] as String).toSet())
                    ChoiceChip(
                      label: Text(club),
                      selected: filter == club,
                      onSelected: (v) =>
                          refresh(() => filter = v ? club : null),
                    ),
                ],
              ),
              tile(l(clipLabel), rows.length),
              tile(l(shotLabel), count(rows)),
              tile(
                l('人工核對數量一致|Reviewed count matches|確認数一致|확인 수 일치'),
                '${reviewed.where((e) => e['hits'] == e['actual']).length} / ${reviewed.length}',
              ),
              if (offsets.isNotEmpty) ...[
                tile(l(sideLabel), '${mean.toStringAsFixed(1)}%'),
                tile(
                  'σ',
                  spread == null ? '—' : '${spread.toStringAsFixed(1)}%',
                ),
                SizedBox(
                  height: 110,
                  width: double.infinity,
                  child: CustomPaint(painter: Dispersion(offsets)),
                ),
                Text(
                  l(
                    '每點為球路首尾的水平差，占畫面寬度百分比。不是落點。|Each dot shows net horizontal travel as % of frame width, not a landing position.|画面幅に対する水平移動率。落下地点ではありません。|화면 너비 대비 수평 이동률이며 낙하지점이 아닙니다.',
                  ),
                ),
              ],
              for (final club in clubs)
                if (rows.any((r) => r['club'] == club && r['carryYd'] != null))
                  tile(
                    '$club · ${l(carryLabel)}',
                    averageCarry(rows, club).toStringAsFixed(1),
                  ),
              if (rows.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'export'),
                  icon: const Icon(Icons.file_download_outlined),
                  label: Text(l(exportLabel)),
                ),
            ],
            if (tab == 4) ...[
              Text(
                l(
                  '球桿與情境・套用到新影片|Club and scene for new clips|新規動画のクラブと環境|새 영상의 클럽 및 환경',
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (int i = 0; i < clubs.length; i++)
                    ChoiceChip(
                      label: Text(clubs[i]),
                      selected: prefs.club == i,
                      onSelected: (_) => refresh(() => prefs.club = i),
                    ),
                ],
              ),
              const Divider(),
              Wrap(
                spacing: 6,
                children: [
                  for (int i = 0; i < scenes.length; i++)
                    ChoiceChip(
                      label: Text(l(scenes[i])),
                      selected: prefs.scene == i,
                      onSelected: (_) => refresh(() => prefs.scene = i),
                    ),
                ],
              ),
              SwitchListTile(
                title: Text(l('語音播報桿數|Speak shot count|打数読み上げ|타수 음성 안내')),
                value: prefs.voice,
                onChanged: (v) => refresh(() => prefs.voice = v),
              ),
              tile('Fairway Lab', '0.3.0'),
            ],
          ];
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * .82,
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          l(names[tab]),
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                      ),
                      const CloseButton(),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(tab),
                      padding: const EdgeInsets.all(16),
                      children: items,
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        for (int i = 0; i < 5; i++)
                          Expanded(
                            child: TextButton(
                              onPressed: () => refresh(() => tab = i),
                              style: TextButton.styleFrom(
                                foregroundColor: tab == i
                                    ? lime
                                    : Colors.white70,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    [
                                      Icons.home_outlined,
                                      Icons.golf_course,
                                      Icons.timeline,
                                      Icons.bar_chart,
                                      Icons.person_outline,
                                    ][i],
                                  ),
                                  SizedBox(
                                    height: 22,
                                    child: FittedBox(child: Text(l(names[i]))),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    await prefs.write();
    if (!mounted || result == null) return;
    if (result == 'camera') return record();
    if (result == 'file') return load(source: ImageSource.gallery);
    if (result == 'demo') return load(demo: 0);
    if (result == 'history') return history();
    if (result.startsWith('pair')) {
      final id = int.parse(result.substring(4));
      final entry = entries.firstWhere((e) => e['id'] == id);
      endUs = null;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PairReview(
            video!,
            File('${dir.path}/$id.mp4'),
            points.first.us,
            entry['launchUs'][0],
            lang,
          ),
        ),
      );
      return;
    }
    if (result == 'pose') return inspectPose();
    if (result.startsWith('shot'))
      return replay(int.parse(result.substring(4)));
    if (result == 'save' && stored) {
      for (final v in values.entries) info[v.key] = num.tryParse(v.value);
      await persist(activeFile, info);
      notice(l('已儲存|Saved|保存済み|저장됨'));
    } else if (result == 'export') {
      try {
        await bridge.invokeMethod(
          'export',
          csv(
            entries
                .where((e) => filter == null || e['club'] == filter)
                .toList(),
          ),
        );
      } catch (_) {
        notice(t(31));
      }
    } else if (int.tryParse(result) != null) {
      await load(saved: File('${dir.path}/$result.mp4'));
    }
  }
}

double averageCarry(List<Meta> items, String club) {
  final vals = items
      .where((e) => e['club'] == club)
      .map((e) => e['carryYd'])
      .whereType<num>()
      .toList();
  return vals.isEmpty ? 0 : vals.reduce((a, b) => a + b) / vals.length;
}

class Dispersion extends CustomPainter {
  final List<double> offsets;
  Dispersion(this.offsets);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = Colors.white38;
    c.drawLine(Offset(s.width / 2, 0), Offset(s.width / 2, s.height), p);
    for (int i = 0; i < offsets.length; i++) {
      c.drawCircle(
        Offset(
          (.5 + offsets[i] / 200) * s.width,
          8 + (i % 10) * (s.height - 16) / 9,
        ),
        3,
        p..color = lime,
      );
    }
  }

  @override
  bool shouldRepaint(Dispersion old) => true;
}

// Both videos use their own observed launch timestamp as time zero.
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
  late final Duration original = widget.first.value.position;
  bool ready = false, failed = false, seeking = false;
  double offset = 0, lo = 0, hi = 0;
  @override
  void initState() {
    super.initState();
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
    if (seeking || !mounted) return;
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
                Slider(
                  min: lo,
                  max: hi,
                  value: offset,
                  onChanged: (v) => setState(() => offset = v),
                  onChangeEnd: move,
                ),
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
