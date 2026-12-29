part of 'main.dart';

const bridge = MethodChannel('fairway/track');
const clubs = [
  'D',
  '3W',
  '5W',
  '4H',
  '5I',
  '6I',
  '7I',
  '8I',
  '9I',
  'PW',
  'GW',
  'SW',
  'LW',
];
const scenes = [
  '順光|Daylight|順光|순광',
  '逆光|Backlight|逆光|역광',
  '夜間|Night|夜間|야간',
  '陰天|Cloudy|曇天|흐림',
  '室內|Indoor|室内|실내',
  '干擾|Clutter|干渉|방해물',
];
String tr(int lang, String text) => text.split('|')[lang];
const stopLabel = '停止連拍|End session|連続撮影停止|연속 촬영 중지';
const loopLabel = '分段連拍|Repeat recording|連続録画|반복 녹화';
const loopHint =
    '每段 58 秒，分析與回放期間暫停錄影。回放 5 秒後自動再錄，按停止結束。|58s clips. Recording pauses during analysis and 5s replay, then restarts. Tap Stop to end.|58秒ごとに解析し、5秒の再生後に録画再開。停止で終了。|58초 촬영 후 분석 및 5초 재생 동안 일시 중지하고 다시 녹화합니다. 정지를 눌러 종료하세요.';
const multiple = '多桿模式|Multi-shot|連続打球|다중 타구';
const profile = '我的設定|Profile|設定|설정';
const stats = '統計|Stats|統計|통계';
const analyzeTitle = '分析|Analysis|解析|분석';
const practice = '練習|Practice|練習|연습';
const home = '首頁|Home|ホーム|홈';
const unknown = '資料不足|Unavailable|データ不足|데이터 부족';
const safety = '手機過熱或空間不足|Device hot or low on space|高温または容量不足|과열 또는 저장 공간 부족';
const segmentHelp =
    '錄完分析，每桿播放前 3 秒至後 5 秒，依原片長度裁切。|After recording, replay from 3s before to 5s after each hit, within the clip.|録画後に各打球の前3秒・後5秒を動画内で再生。|녹화 후 각 타구 전 3초부터 후 5초까지 재생합니다.';
const clipLabel = '影片|Clips|動画|영상';
const shotLabel = '偵測桿數|Detected shots|検出打数|감지 타수';
const carryLabel = '實測飛行距離 (yd)|Reference carry (yd)|実測キャリー (yd)|실측 캐리 (yd)';
const speedLabel = '實測球速 (m/s)|Reference speed (m/s)|実測球速 (m/s)|실측 볼 속도 (m/s)';
const angleLabel = '實測發射角 (°)|Reference launch (°)|実測打出角 (°)|실측 발사각 (°)';
const baseline =
    '單桿對照值・留空代表未知|Single-shot reference · optional|単打の実測値・任意|단일 샷 실측값 · 선택';
const reference =
    '實際擊球數（空揮填 0）|Actual shots (0 for no hit)|実打数（空振りは0）|실제 타수 (헛스윙은 0)';
const save = '儲存|Save|保存|저장';
const exportLabel = '匯出 CSV|Export CSV|CSV 出力|CSV 내보내기';
const modelLabel = '試算|Simulator|試算|계산';
const poseLabel = '分析暫停畫面|Analyze still|静止画解析|정지 화면 분석';
const sideLabel = '畫面水平位移|Screen displacement|画面水平変位|화면 수평 변위';
const sampleLabel = '分析時間|Analysis time|処理時間|분석 시간';
const compareLabel = '比較軌跡|Compare paths|軌跡比較|궤적 비교';
const glareLabel = '高亮像素占比|Bright pixels|高輝度画素|밝은 픽셀';
const noHitHint =
    '確認白球在綠圈內，起球前靜止一秒。|Place the ball inside the ring and hold still for a second.|球を円内に置き、1秒静止。|공을 원 안에 두고 1초 정지하세요.';
const steadyHint =
    '保持機位，下一組用相同球桿比較。|Keep the camera fixed and repeat with the same club.|カメラを固定して同じクラブで比較。|카메라를 고정하고 같은 클럽으로 비교하세요.';
const sunHint =
    '亮部較多，請避開直射並嘗試降低曝光。|Many bright pixels. Avoid direct sun and lower exposure.|直射光を避け、露出を下げてください。|직사광선을 피하고 노출을 낮춰 보세요.';
const languageTags = ['zh-TW', 'en-US', 'ja-JP', 'ko-KR'];

class FieldSettings {
  int lang = 0, scene = 0, club = 0;
  bool multi = false, voice = false, loop = false;
  Future<File> get file async => File(
    '${(await getApplicationDocumentsDirectory()).path}/preferences.json',
  );
  Future<void> restore() async {
    try {
      final data = jsonDecode(await (await file).readAsString());
      lang = (data['language'] as int).clamp(0, 3);
      scene = (data['scene'] as int).clamp(0, scenes.length - 1);
      club = (data['club'] as int).clamp(0, clubs.length - 1);
      multi = data['multi'] == true;
      voice = data['voice'] == true;
    } catch (_) {
      /* A fresh install uses local defaults. */
    }
  }

  Future<void> write() async {
    await (await file).writeAsString(
      jsonEncode({
        'language': lang,
        'scene': scene,
        'club': club,
        'multi': multi,
        'voice': voice,
      }),
    );
  }
}

typedef Meta = Map<String, dynamic>;
List<List<Sample>> splitShots(List rows) {
  final groups = <int, List<Sample>>{};
  for (final row in rows) {
    groups.putIfAbsent(row[4] as int, () => []).add((
      us: row[0] as int,
      frame: row[3] as int,
      p: Offset(row[1], row[2]),
    ));
  }
  return groups.values.toList();
}

double? dx(List<Sample> list) =>
    list.length < 2 ? null : 100 * (list.last.p.dx - list.first.p.dx);
({int start, int end}) window(int impact, int total) =>
    (start: max(0, impact - 3000000), end: min(total, impact + 5000000));
File metadata(File file) => File('${file.path}.json');
Future<void> persist(File file, Meta data) async {
  final side = metadata(file);
  final tmp = File('${side.path}.tmp');
  await tmp.writeAsString(jsonEncode(data), flush: true);
  await tmp.rename(side.path);
}

Future<Meta?> readMeta(File file) async {
  try {
    return jsonDecode(await metadata(file).readAsString()) as Meta;
  } catch (_) {
    return null;
  }
}

String csv(List<Meta> entries) {
  const keys = [
    'id',
    'device',
    'source',
    'club',
    'scene',
    'frames',
    'fps',
    'glare',
    'ms',
    'hits',
    'actual',
    'carryYd',
    'speedMs',
    'launchDeg',
    'dxPct',
  ];
  String quote(dynamic v) {
    var s = v?.toString() ?? '';
    if (v is String && RegExp(r'^\s*[=+@-]').hasMatch(s)) s = "'" + s;
    return '"${s.replaceAll('"', '""')}"';
  }

  return [
    keys.join(','),
    for (final item in entries) keys.map((key) => quote(item[key])).join(','),
  ].join('\r\n');
}

// Still-air example using the same fixed drag/lift priors as evaluation/estimate.py.
// Inputs are supplied by the user, never inferred from a monocular trace.
({double carry, double apex, double descent}) simulate(
  double speed,
  double angle,
) {
  double x = 0,
      y = 0,
      apex = 0,
      vx = speed * cos(angle * pi / 180),
      vy = speed * sin(angle * pi / 180);
  const dt = .005;
  for (int i = 0; i < 6000; i++) {
    if (y + dt * vy < 0) {
      x -= y * vx / vy;
      break;
    }
    x += dt * vx;
    y += dt * vy;
    apex = max(apex, y);
    final k = sqrt(vx * vx + vy * vy);
    final ax = -k * (.00485 * vx + .00365 * vy),
        ay = k * (.00365 * vx - .00485 * vy) - 9.81;
    vx += ax * dt;
    vy += ay * dt;
  }
  return (carry: x / .9144, apex: apex, descent: atan2(-vy, vx) * 180 / pi);
}

class Skeleton extends CustomPainter {
  final Map<int, Offset> joints;
  Skeleton(this.joints);
  @override
  void paint(Canvas c, Size s) {
    final brush = Paint()
      ..strokeWidth = 2.5
      ..color = lime
      ..strokeCap = StrokeCap.round;
    Offset xy(int i) =>
        Offset(joints[i]!.dx * s.width, joints[i]!.dy * s.height);
    for (final chain in const [
      [15, 13, 11, 12, 14, 16],
      [11, 23, 24, 12],
      [23, 25, 27, 31],
      [24, 26, 28, 32],
    ]) {
      for (int i = 1; i < chain.length; i++) {
        final a = chain[i - 1], b = chain[i];
        if (joints.containsKey(a) && joints.containsKey(b))
          c.drawLine(xy(a), xy(b), brush);
      }
    }
    for (final i in joints.keys.where(
      (i) => i == 0 || i >= 11 && i <= 16 || i >= 23 && i <= 28,
    ))
      c.drawCircle(xy(i), 3, brush..color = Colors.white);
  }

  @override
  bool shouldRepaint(Skeleton old) => old.joints != joints;
}
