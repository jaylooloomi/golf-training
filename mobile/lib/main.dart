import 'dart:io';
import 'capture.dart';
import 'package:file_selector/file_selector.dart' as files;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: lime,
          brightness: Brightness.dark,
          primary: lime,
        ),
        scaffoldBackgroundColor: const Color(0xff081e1a),
      ),
      home: const Practice(),
    ),
  );
}

const lime = Color(0xffcbfa76);
const clips = ['straight', 'left', 'right', 'occlusion', 'clutter', 'empty'];
const strings = [
  [
    '錄影',
    '匯入',
    '沙盒',
    '紀錄',
    '分析中…',
    '未偵測到擊球',
    '追蹤點',
    '請使用直式 SDR 單桿影片，限 60 秒',
    '固定後鏡頭，白球對準圓圈高度，靜止一秒再揮桿',
    '直球',
    '左曲',
    '右曲',
    '遮擋',
    '干擾',
    '空景',
    '音樂',
    '靜音',
    '環境音',
    '無紀錄',
    '刪除',
    '取消',
    '實拍',
    '音訊無法播放',
    '相簿',
    '檔案',
    '請選擇直式影片',
    '影片超過 60 秒，請裁短後再匯入',
    '偵測到多桿，請裁成單桿影片',
    '無法讀取影片，請改用原始 SDR 影片',
    '錄影失敗，請重試或匯入影片',
    '請在設定中允許相機權限',
    '空間不足或無法儲存影片',
  ],
  [
    'Record',
    'Import',
    'Lab',
    'History',
    'Analyzing…',
    'No shot detected',
    'points',
    'Use one portrait SDR shot up to 60s',
    'Fix the rear camera. Align the ball with the ring and hold for 1s.',
    'Straight',
    'Left',
    'Right',
    'Occlusion',
    'Clutter',
    'Empty',
    'Music',
    'Mute',
    'Ambience',
    'No clips',
    'Delete',
    'Cancel',
    'Practice',
    'Audio unavailable',
    'Gallery',
    'Files',
    'Choose a portrait video',
    'Trim the clip to 60 seconds or less',
    'Multiple shots. Trim to one shot',
    'Cannot read video. Try an SDR original',
    'Camera failed. Retry or import a video',
    'Allow camera access in Settings',
    'Cannot save video. Check free space',
  ],
  [
    '撮影',
    '読込',
    'テスト',
    '履歴',
    '解析中…',
    '打球なし',
    '検出点',
    '縦向き SDR、60 秒以内の一打のみ',
    '背面カメラを固定し、球を円の高さに合わせ、1 秒静止',
    '直進',
    '左',
    '右',
    '遮蔽',
    '混雑',
    '空景',
    '音楽',
    '消音',
    '環境音',
    '履歴なし',
    '削除',
    '戻る',
    '練習',
    '音声エラー',
    'アルバム',
    'ファイル',
    '縦向きの動画を選択してください',
    '60 秒以内に切り取ってください',
    '複数の打球を検出。一打に切り取ってください',
    '元の SDR 動画をお試しください',
    '撮影失敗。再試行または動画を読み込んでください',
    '設定でカメラを許可してください',
    '保存できません。空き容量を確認してください',
  ],
  [
    '촬영',
    '가져오기',
    '테스트',
    '기록',
    '분석 중…',
    '타구 없음',
    '감지점',
    '세로 SDR 영상 한 타, 최대 60초',
    '후면 카메라를 고정하고 공을 원 높이에 맞춘 뒤 1초 정지',
    '직선',
    '왼쪽',
    '오른쪽',
    '가림',
    '방해물',
    '빈 장면',
    '음악',
    '음소거',
    '환경음',
    '기록 없음',
    '삭제',
    '취소',
    '연습',
    '오디오 오류',
    '앨범',
    '파일',
    '세로 영상을 선택하세요',
    '60초 이하로 잘라 주세요',
    '여러 타구가 감지됨. 한 타만 남겨 주세요',
    '원본 SDR 영상을 사용하세요',
    '촬영 실패. 다시 시도하거나 영상을 가져오세요',
    '설정에서 카메라 권한을 허용하세요',
    '저장 실패. 여유 공간을 확인하세요',
  ],
];
typedef Sample = ({int us, int frame, Offset p});
List<Sample> parse(List data) => [
  for (final row in data)
    (us: row[0] as int, frame: row[3] as int, p: Offset(row[1], row[2])),
];
bool connected(Sample a, Sample b) =>
    b.us > a.us && b.frame == a.frame + 1 && b.us - a.us <= 50000;

int clipError(Object issue) {
  if (issue is FileSystemException) return 31;
  if (issue is PlatformException) {
    return switch (issue.code) {
      'portrait' => 25,
      'length' => 26,
      'multiple' => 27,
      _ => 28,
    };
  }
  return 28;
}

class Practice extends StatefulWidget {
  const Practice({super.key});
  @override
  State<Practice> createState() => _PracticeState();
}

class _PracticeState extends State<Practice> {
  int lang = 0, music = 0, label = 21;
  String t(int i) => strings[lang][i];
  final player = AudioPlayer();
  final ambient = AudioPlayer();
  VideoPlayerController? video;
  List<Sample> points = [];
  bool busy = false;
  bool selecting = false;
  int? error;
  Future<Directory> get folder async => Directory(
    '${(await getApplicationDocumentsDirectory()).path}/shots',
  ).create(recursive: true);
  @override
  void dispose() {
    video?.dispose();
    player.dispose();
    ambient.dispose();
    super.dispose();
  }

  bool switching = false;
  Future<void> sound(int n) async {
    if (switching) return;
    switching = true;
    try {
      await player.stop();
      await ambient.stop();
      if (n != 0) {
        for (final p in [if (n < 6) player, ambient]) {
          // One audio focus owner for both tracks.
          await p.setAudioContext(
            AudioContext(
              android: AudioContextAndroid(
                audioFocus: p == ambient && n < 6
                    ? AndroidAudioFocus.none
                    : AndroidAudioFocus.gain,
              ),
            ),
          );
          await p.setReleaseMode(ReleaseMode.loop);
          await p.play(
            AssetSource(p == ambient ? 'F.mp3' : '${'ABCDE'[n - 1]}.mp3'),
            volume: p == ambient ? 0.20 : 0.40,
          );
        }
      }
      if (mounted) setState(() => music = n);
    } catch (_) {
      await Future.wait([player.stop(), ambient.stop()]);
      if (mounted) setState(() => music = 0);
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t(22))));
    } finally {
      switching = false;
    }
  }

  Future<XFile?> pick(ImageSource source) async {
    if (source == ImageSource.camera) {
      final path = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => Capture(hint: t(8), failure: t(29), denied: t(30)),
        ),
      );
      return path == null ? null : XFile(path);
    }
    final useFiles = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(t(23)),
              onTap: () => Navigator.pop(ctx, false),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: Text(t(24)),
              onTap: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      ),
    );
    if (useFiles == null) return null;
    if (!useFiles) return ImagePicker().pickVideo(source: ImageSource.gallery);
    return files.openFile(
      acceptedTypeGroups: const [
        files.XTypeGroup(label: 'Video', mimeTypes: ['video/*']),
      ],
    );
  }

  Future<void> load({int? demo, File? saved, ImageSource? source}) async {
    if (busy) return;
    setState(() {
      busy = true;
      selecting = source != null;
      error = null;
    });
    VideoPlayerController? next;
    File? pending;
    try {
      await video?.pause();
      File file;
      if (demo != null) {
        final asset = '${clips[demo]}.mp4';
        file = File('${(await getTemporaryDirectory()).path}/$asset');
        final data = await rootBundle.load('assets/$asset');
        await file.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } else if (saved != null) {
        file = saved;
      } else {
        final picked = await pick(source!);
        if (!mounted) return;
        setState(() => selecting = false);
        if (picked == null) return;
        file = File(
          '${(await folder).path}/${DateTime.now().millisecondsSinceEpoch}.mp4',
        );
        pending = file;
        await picked.saveTo(file.path);
      }
      final rows = await const MethodChannel(
        'fairway/track',
      ).invokeListMethod('analyze', file.path);
      final samples = parse(rows!);
      await video?.dispose();
      video = null;
      next = VideoPlayerController.file(
        file,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await next.initialize();
      await next.setVolume(0);
      await next.setPlaybackSpeed(.25);
      await next.seekTo(
        Duration(
          microseconds: samples.isEmpty
              ? 0
              : (samples.first.us - 200000).clamp(0, 60000000).toInt(),
        ),
      );
      if (!mounted) return;
      video = next;
      next = null;
      pending = null;
      points = samples;
      label = demo == null ? 21 : 9 + demo;
      await video!.play();
    } catch (issue) {
      error = clipError(issue);
      final old = video;
      video = null;
      points = [];
      await old?.dispose();
    } finally {
      if (mounted) setState(() => busy = false);
      await next?.dispose();
      if (pending != null && await pending.exists()) await pending.delete();
    }
  }

  Future<void> history() async {
    final files =
        (await (await folder)
              .list()
              .where((e) => e is File && e.path.endsWith('.mp4'))
              .cast<File>()
              .toList())
          ..sort((a, b) => b.path.compareTo(a.path));
    if (!mounted) return;
    final chosen = await showModalBottomSheet<File>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => SafeArea(
          child: files.isEmpty
              ? ListTile(title: Text(t(18)))
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: files.length,
                  itemBuilder: (ctx, i) {
                    final f = files[i];
                    final date = DateTime.fromMillisecondsSinceEpoch(
                      int.parse(f.uri.pathSegments.last.split('.').first),
                    ).toString().substring(0, 19);
                    return ListTile(
                      title: Text(date),
                      onTap: () => Navigator.pop(ctx, f),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: ctx,
                            builder: (d) => AlertDialog(
                              title: Text(date),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(d),
                                  child: Text(t(20)),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(d, true),
                                  child: Text(t(19)),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            if (video?.dataSource == f.uri.toString()) {
                              await video?.dispose();
                              if (mounted) setState(() => video = null);
                            }
                            await f.delete();
                            if (ctx.mounted) refresh(() => files.remove(f));
                          }
                        },
                      ),
                    );
                  },
                ),
        ),
      ),
    );
    if (chosen != null && mounted) await load(saved: chosen);
  }

  Widget action(int i, IconData icon, VoidCallback f) => Expanded(
    child: TextButton(
      onPressed: busy ? null : f,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 26),
          const SizedBox(height: 5),
          SizedBox(height: 21, child: FittedBox(child: Text(t(i)))),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final v = video;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'FAIRWAY   /   LAB',
                        style: TextStyle(
                          letterSpacing: 2,
                          fontWeight: FontWeight.w900,
                          fontSize: 19,
                          color: lime,
                        ),
                      ),
                    ),
                  ),
                  PopupMenuButton<int>(
                    icon: Icon(
                      music == 0 ? Icons.volume_off_outlined : Icons.music_note,
                    ),
                    onSelected: sound,
                    initialValue: music,
                    itemBuilder: (_) => [
                      for (int i = 0; i <= 6; i++)
                        PopupMenuItem(
                          value: i,
                          child: Text(
                            i == 0
                                ? t(16)
                                : i == 6
                                ? t(17)
                                : '${t(15)}  ${'ABCDE'[i - 1]}',
                          ),
                        ),
                    ],
                  ),
                  PopupMenuButton<int>(
                    onSelected: (n) => setState(() => lang = n),
                    initialValue: lang,
                    itemBuilder: (_) => [
                      for (int i = 0; i < 4; i++)
                        PopupMenuItem(
                          value: i,
                          child: Text(['繁體中文', 'English', '日本語', '한국어'][i]),
                        ),
                    ],
                    child: SizedBox(
                      width: 50,
                      child: Center(
                        child: Text(['中文', 'EN', '日本', '한국'][lang]),
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: ColoredBox(
                    color: const Color(0xff12382e),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (v == null)
                          CustomPaint(painter: Trace(null, 0))
                        else
                          Center(
                            child: AspectRatio(
                              aspectRatio: v.value.aspectRatio,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  VideoPlayer(v),
                                  ValueListenableBuilder(
                                    valueListenable: v,
                                    builder: (_, value, child) => CustomPaint(
                                      painter: Trace(
                                        points,
                                        value.position.inMicroseconds,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (v == null)
                          Align(
                            alignment: const Alignment(0, -.32),
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                error == null ? t(8) : t(error!),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 18,
                                  height: 1.6,
                                ),
                              ),
                            ),
                          ),
                        if (busy && !selecting)
                          const ColoredBox(
                            color: Colors.black54,
                            child: Center(child: CircularProgressIndicator()),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 46,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    busy && !selecting
                        ? t(4)
                        : v == null
                        ? t(7)
                        : '${t(label)}  ·  ${points.isEmpty ? t(5) : "${points.length} ${t(6)}"}',
                  ),
                ),
              ),
              SizedBox(
                height: 48,
                child: v == null
                    ? FilledButton(
                        onPressed: busy ? null : () => load(demo: 0),
                        child: Text('${t(2)}   /   ${t(9)}  ▶'),
                      )
                    : ValueListenableBuilder(
                        valueListenable: v,
                        builder: (_, value, child) => Row(
                          children: [
                            IconButton(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      if (value.isPlaying) {
                                        await v.pause();
                                      } else {
                                        if (value.isCompleted)
                                          await v.seekTo(Duration.zero);
                                        await v.play();
                                      }
                                    },
                              icon: Icon(
                                value.isPlaying
                                    ? Icons.pause
                                    : Icons.play_arrow,
                              ),
                            ),
                            Expanded(
                              child: VideoProgressIndicator(
                                v,
                                allowScrubbing: !busy,
                                colors: const VideoProgressColors(
                                  playedColor: lime,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => v.setPlaybackSpeed(
                                      value.playbackSpeed == 1 ? 0.25 : 1,
                                    ),
                              child: Text('${value.playbackSpeed}×'),
                            ),
                          ],
                        ),
                      ),
              ),
              Row(
                children: [
                  action(
                    0,
                    Icons.videocam_outlined,
                    () => load(source: ImageSource.camera),
                  ),
                  action(
                    1,
                    Icons.file_open_outlined,
                    () => load(source: ImageSource.gallery),
                  ),
                  action(2, Icons.science_outlined, () async {
                    final n = await showModalBottomSheet<int>(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (int i = 0; i < 6; i++)
                              ListTile(
                                title: Text(t(i + 9)),
                                onTap: () => Navigator.pop(ctx, i),
                              ),
                          ],
                        ),
                      ),
                    );
                    if (n != null && mounted) await load(demo: n);
                  }),
                  action(3, Icons.history, history),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Trace extends CustomPainter {
  final List<Sample>? data;
  final int us;
  Trace(this.data, this.us);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = lime;
    if (data == null) {
      final c = Offset(size.width * .5, size.height * .73);
      canvas.drawCircle(c, 15, paint..style = PaintingStyle.stroke);
      canvas.drawCircle(c, 5, paint..style = PaintingStyle.fill);
      return;
    }
    Offset px(Sample a) => Offset(a.p.dx * size.width, a.p.dy * size.height);
    Sample? last;
    for (final a in data!) {
      if (a.us > us) break;
      if (last != null && connected(last, a))
        canvas.drawLine(
          px(last),
          px(a),
          paint..color = const Color(0xffff5635),
        );
      canvas.drawCircle(px(a), 2, paint..color = Colors.white);
      last = a;
    }
    if (last != null) canvas.drawCircle(px(last), 5, paint..color = lime);
  }

  @override
  bool shouldRepaint(Trace old) => us != old.us || data != old.data;
}
