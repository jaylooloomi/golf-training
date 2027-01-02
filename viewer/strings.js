// Keep each translation beside the other languages for the same UI element.
// Numbered slots let each language choose word order independently.
const locales = ['zh-Hant', 'en', 'ja', 'ko'];
const strings = {
  title: ['擊球追蹤沙盒', 'Shot tracker', '弾道追跡ラボ', '샷 추적 실험실'],
  language: ['切換語言', 'Change language', '言語を変更', '언어 변경'],
  help: ['使用說明', 'Help', 'ヘルプ', '도움말'],
  close: ['關閉', 'Close', '閉じる', '닫기'],
  sound: ['聲音', 'Sound', 'サウンド', '소리'],
  soundSettings: ['聲音設定', 'Sound settings', 'サウンド設定', '소리 설정'],
  enableSound: ['開啟聲音', 'Turn on sound', '音をオンにする', '소리 켜기'],
  mute: ['全部靜音', 'Mute all', 'すべて消音', '모두 음소거'],
  music: ['背景音樂', 'Music', 'BGM', '배경 음악'],
  ambient: ['環境音', 'Ambience', '環境音', '환경음'],
  musicVolume: ['背景音樂音量', 'Music volume', 'BGM の音量', '배경 음악 음량'],
  ambientVolume: ['環境音音量', 'Ambience volume', '環境音の音量', '환경음 음량'],
  A: ['晨光果嶺', 'Morning Green', '朝のグリーン', '아침의 그린'],
  B: ['揮桿節拍', 'Swing Rhythm', 'スイングのリズム', '스윙 리듬'],
  C: ['暮色球道', 'Dusk Fairway', '夕暮れのフェアウェイ', '노을빛 페어웨이'],
  D: ['慢鏡之間', 'In Slow Motion', 'スローモーション', '슬로 모션'],
  E: ['會館午後', 'Clubhouse PM', 'クラブハウスの午後', '클럽하우스의 오후'],
  F: ['林間微風', 'Forest Breeze', '森のそよ風', '숲속의 산들바람'],
  soundHint: [
    '調至 0% 可單獨關閉該音軌。切換到其他分頁時會暫停播放。',
    'Set either volume to 0% to mute that track. Sound pauses when you switch tabs.',
    '各音量を 0% にすると個別に消音できます。別のタブに移動すると音が止まります。',
    '각 음량을 0%로 설정하면 해당 소리가 꺼집니다. 다른 탭으로 이동하면 재생이 일시 중지됩니다.'
  ],
  silent: [
    '兩個音軌的音量皆為 0%，請調高音量。', 'Both tracks are at 0%. Raise a volume to listen.',
    '両方の音量が 0% です。音量を上げてください。', '두 음량이 모두 0%입니다. 음량을 높여 주세요.'
  ],
  soundError: [
    '{0}無法播放，請確認音檔和瀏覽器播放權限。', 'Cannot play {0}. Check the audio file and browser permissions.',
    '{0}を再生できません。音声ファイルとブラウザの権限を確認してください。', '{0} 재생에 실패했습니다. 파일과 브라우저 권한을 확인해 주세요.'
  ],
  scenarios: ['測試場景', 'Scenarios', 'シナリオ', '테스트 장면'],
  count: ['{0} 段影片', '{0} clips', '動画 {0} 本', '영상 {0}개'],
  straight: ['直球', 'Straight', '直進', '직진'],
  left: ['左偏球', 'Left', '左方向', '왼쪽'],
  right: ['右偏球', 'Right', '右方向', '오른쪽'],
  occlusion: ['短暫遮擋', 'Occlusion', '一時遮蔽', '일시 가림'],
  clutter: ['白色干擾物', 'White clutter', '白い障害物', '흰 장애물'],
  empty: ['空揮', 'Whiff', '空振り', '헛스윙'],
  day: ['日間', 'Day', '昼間', '주간'],
  night: ['夜間', 'Night', '夜間', '야간'],
  layers: ['回放圖層', 'Overlays', '表示レイヤー', '화면 표시'],
  path: ['追蹤軌跡', 'Ball path', '追跡軌道', '궤적'],
  truth: ['真值球心', 'Truth', '正解位置', '정답'],
  errors: ['漏追與偏離', 'Errors', '追跡ミス', '오류'],
  video: ['沙盒模擬擊球影片', 'Simulated shot video', 'ショットのシミュレーション動画', '샷 시뮬레이션 영상'],
  loading: ['載入影片中…', 'Loading video…', '動画を読み込み中…', '영상 불러오는 중…'],
  sim: ['模擬回放', 'Simulation', 'シミュレーション', '시뮬레이션'],
  guidePeak: [
    '最大偏差會跳到擊球後 0.5 秒內球心誤差最大的一格，只比較球可見且有預測的位置。漏追另計。',
    'Peak error jumps to the largest center error in the first 0.5 s after impact. Only visible balls with a prediction count. Misses are separate.',
    '最大誤差で打球後0.5秒以内に球心のずれが最大のコマへ移動します。見える球に予測がある場合のみ対象とし、見逃しは別に集計します。',
    '최대 오차는 타격 후 0.5초 이내에 중심 오차가 가장 큰 프레임으로 이동합니다. 공이 보이고 예측값이 있는 경우만 비교하며 놓친 공은 따로 집계합니다.'
  ],
  retry: ['重新載入', 'Retry', '再読み込み', '다시 시도'],
  peak: ['最大偏差', 'Peak error', '最大誤差', '최대 오차'],
  videoError: [
    '無法載入這段影片。請確認 MP4 與資料檔放在同一資料夾，並使用支援此格式的瀏覽器。',
    'Cannot load this clip. Keep the MP4 beside the data file and use a browser that supports this video format.',
    '動画を読み込めません。MP4 をデータと同じフォルダに置き、この形式に対応したブラウザをお使いください。',
    '영상을 불러올 수 없습니다. MP4 파일을 데이터 파일과 같은 폴더에 두고 이 형식을 지원하는 브라우저를 사용해 주세요.'
  ],
  dataError: [
    '找不到回放資料。請確認已解壓縮完整資料夾，並將 data.js 放在本頁旁。',
    'Replay data is missing. Extract the whole folder and keep data.js beside this page.',
    '再生データが見つかりません。フォルダ全体を展開し、data.js をこのページと同じ場所に置いてください。',
    '재생 데이터를 찾을 수 없습니다. 폴더 전체의 압축을 풀고 data.js를 이 페이지와 같은 위치에 두세요.'
  ],
  timeline: ['逐格時間軸', 'Frame timeline', 'フレーム単位のタイムライン', '프레임 타임라인'],
  previous: ['上一格', 'Previous frame', '前のフレーム', '이전 프레임'],
  next: ['下一格', 'Next frame', '次のフレーム', '다음 프레임'],
  play: ['播放', 'Play', '再生', '재생'],
  pause: ['暫停', 'Pause', '一時停止', '일시 중지'],
  space: ['空白鍵', 'Space', 'スペース', '스페이스바'],
  speed: ['播放速度', 'Playback speed', '再生速度', '재생 속도'],
  score: ['單桿評分', 'Shot score', 'ショット評価', '샷 평가'],
  pass: ['通過', 'Pass', '合格', '통과'],
  fail: ['未通過', 'Fail', '不合格', '실패'],
  coverage: ['可見影格命中率', 'Visible frames on target', '可視フレームの追跡精度', '보이는 프레임의 적중률'],
  emptyTrial: ['空揮測試', 'Whiff test', '空振りテスト', '헛스윙 테스트'],
  noFalse: ['無誤報', 'No alert', '誤検出なし', '오탐 없음'],
  falseAlarm: ['誤報', 'False alert', '誤検出', '오탐'],
  counts: ['觸發 {0} 次，輸出 {1} 個球心', 'Triggers {0} · Centers {1}', '検出 {0} 回 · 球心 {1} 点', '감지 {0}회 · 중심점 {1}개'],
  threshold: ['擊球後 0.5 秒內 · 目標 ≥ 90%', 'First 0.5 s · Target ≥ 90%', '打球後 0.5 秒間 · 目標 ≥ 90%', '타격 후 0.5초 · 목표 ≥ 90%'],
  strip: ['各影格評分，點按可定位', 'Select a frame to see its score', 'フレームを選択して結果を確認', '프레임을 선택해 결과 보기'],
  hit: ['命中', 'Hit', '正解', '적중'],
  miss: ['漏追', 'Miss', '未追跡', '누락'],
  error: ['偏離', 'Off', 'ずれ', '이탈'],
  invisible: ['不可辨識', 'Not visible', '判別不可', '식별 불가'],
  frame: ['第 {0} 格', 'Frame {0}', 'フレーム {0}', '{0}번 프레임'],
  delta: ['擊球時間差', 'Impact time error', '打球時刻の誤差', '타격 시점 오차'],
  p95: ['球心誤差 P95', 'Center error P95', '球心誤差 P95', '중심 오차 P95'],
  undetected: ['漏偵測', 'Missed', '未検出', '미감지'],
  firstFalse: ['首次誤報', 'First false alert', '初の誤検出', '첫 오탐'],
  repeated: ['重複觸發', 'Repeat trigger', '重複検出', '중복 감지'],
  late: ['觸發超時', 'Timing error', '検出時間外', '시간 초과'],
  firstMiss: ['首次漏追', 'First miss', '初の未追跡', '첫 누락'],
  firstError: ['首次偏離', 'First offset', '最初のずれ', '첫 이탈'],
  locate: ['定位{0} · {1}', '{0} · {1}', '{0} · {1}', '{0} · {1}'],
  replay: ['從頭回放', 'Replay from start', '最初から再生', '처음부터 재생'],
  impact: ['定位擊球時刻', 'Jump to impact', '打球時点に移動', '타격 시점으로 이동'],
  metrics: ['彈道數據', 'Ball flight', '弾道データ', '탄도 데이터'],
  item: ['項目', 'Metric', '項目', '항목'],
  estimate: ['實驗估算', 'Estimate', '試算値', '추정값'],
  groundTruth: ['沙盒真值', 'Simulated', '設定値', '참값'],
  velocity: ['初速', 'Speed', '初速', '초속'],
  angle: ['發射角', 'Launch', '打出角', '발사각'],
  distance: ['飛行距離', 'Carry', 'キャリー', '비거리'],
  yards: [' 碼', ' yd', ' yd', ' 야드'],
  noShot: [
    '空揮沒有擊球，不計算彈道數據。', 'No contact, so there is no flight data.',
    '空振りのため弾道データはありません。', '헛스윙이므로 탄도 데이터가 없습니다.'
  ],
  model: [
    '使用已校正的相機參數估算。這組沙盒結果尚未經實機驗證。',
    'Estimates use a calibrated camera. Real shots are still unverified.',
    'カメラの校正値を使った試算です。実機での精度は未検証です。',
    '보정한 카메라 값을 사용했습니다. 실제 기기에서는 아직 검증하지 않았습니다.'
  ],
  noEstimate: [
    '資料不足，未提供實驗估算。', 'Insufficient data for an estimate.',
    'データ不足のため試算できません。', '데이터가 부족해 추정할 수 없습니다.'
  ],
  guide: ['回放與評分方式', 'Replay and scoring', '再生と採点方法', '재생 및 평가 방법'],
  guideControls: ['逐格檢查', 'Frame-by-frame review', 'コマ送りで確認', '프레임별 확인'],
  guidePlay: [
    '切換場景會先預覽一格。首次播放從頭開始，預設四分之一倍速。按空白鍵播放或暫停，按 ← 或 → 逐格移動。時間軸的刻線代表真實擊球時刻。',
    'Each clip opens on a preview frame. Playback starts at the beginning at ¼ speed by default. Press Space to play or pause and ← or → to step through frames. The timeline tick marks impact.',
    '場面を選ぶとプレビューが表示されます。初回は冒頭から標準で ¼ 倍速で再生します。スペースで再生と一時停止、← と → でコマ送りができます。目盛りは正しい打球時刻を示します。',
    '장면을 선택하면 한 프레임을 미리 보여 줍니다. 첫 재생은 처음부터 기본 ¼배속으로 시작합니다. 스페이스바로 재생과 일시 중지를 전환하고 ← 또는 →로 한 프레임씩 이동합니다. 타임라인의 눈금은 실제 타격 시점입니다.'
  ],
  guidePath: [
    '紅線連接追蹤器逐格輸出的球心，斷線表示該段沒有輸出。開啟真值可見模擬球心的綠點。橘色叉號會標在漏追或偏離時的真實位置。',
    'The red line joins tracked ball centers. Gaps indicate missing predictions. Turn on Truth to see simulated centers in green. Orange crosses mark true positions for missed or off-target frames.',
    '赤線は追跡したボールの中心を結びます。線が途切れた区間は出力がありません。正解位置をオンにすると緑の点が表示され、未追跡やずれのある位置はオレンジの × で示されます。',
    '빨간 선은 추적한 공의 중심을 잇습니다. 선이 끊긴 구간은 추적 결과가 없습니다. 정답을 켜면 실제 중심이 초록색 점으로 표시됩니다. 주황색 ×는 누락이나 이탈이 발생한 위치입니다.'
  ],
  guideScore: ['如何判定通過', 'Passing criteria', '合格基準', '통과 기준'],
  guidePass: [
    '每桿須只觸發一次，時刻誤差須在 ±100 毫秒內。擊球後前 0.5 秒內，可見影格中球心誤差在 5 px 以內的比例須達 90%。空揮須無觸發且無球心輸出。',
    'Each shot must trigger once within ±100 ms of impact. In the first 0.5 s, at least 90% of visible frames must be within 5 px of the true center. A whiff must return no triggers or centers.',
    '打球時刻の ±100 ミリ秒以内に 1 回だけ検出し、打球後 0.5 秒間の可視フレームの 90% 以上で球心誤差が 5 px 以内なら合格です。空振りは検出も球心の出力もゼロとします。',
    '타격 시점의 ±100ms 이내에 한 번만 감지해야 합니다. 타격 후 0.5초 동안 공이 보이는 프레임의 90% 이상에서 중심 오차가 5px 이하여야 합니다. 헛스윙은 감지와 중심점 출력이 모두 없어야 합니다.'
  ],
  guideErrors: [
    '點按色條可跳到對應影格。灰色代表無法辨識的影格，不列入分母。漏追指沒有輸出，偏離指誤差超過 5 px。P95 是有輸出時，球心誤差的第 95 百分位。',
    'Select a colored bar to jump to a frame. Gray frames are not visible and do not count. A miss has no prediction. Off means an error over 5 px. P95 is the 95th percentile of center errors among predictions.',
    '色付きの棒を押すとそのフレームに移動します。灰色は判別できず集計対象外です。未追跡は出力なし、ずれは 5 px を超えた誤差です。P95 は出力のある球心誤差の 95 パーセンタイルです。',
    '색 막대를 누르면 해당 프레임으로 이동합니다. 회색은 식별할 수 없어 계산에서 제외합니다. 누락은 출력이 없고 이탈은 오차가 5px를 넘은 경우입니다. P95는 출력된 중심 오차의 95백분위수입니다.'
  ],
  guideNote: [
    '此處回放預先完成的分析結果。沙盒評分僅適用於這批模擬影片，實機準確度仍需另外驗證。',
    'This replay shows saved results for these simulations. Accuracy on a real device still needs testing.',
    'ここでは解析済みの結果を再生します。採点はこの模擬動画のみが対象で、実機の精度は別途検証が必要です。',
    '미리 분석한 결과를 재생합니다. 이 평가는 해당 모의 영상에만 적용되며 실제 기기에서의 정확도는 별도 검증이 필요합니다.'
  ]
};
