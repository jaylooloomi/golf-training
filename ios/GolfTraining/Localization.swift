import Foundation

/// Language is a display preference only. Recorded shots, club codes, capture
/// state and audio selections keep their existing storage representations.
enum AppLanguage: String, CaseIterable {
    case zhHant = "zh-Hant", en, ja, ko
    static let storageKey = "practice.language.v1"

    static func load(from defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .zhHant
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.storageKey)
    }

    var locale: Locale { Locale(identifier: rawValue) }

    var nativeName: String {
        switch self {
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        }
    }

    /// Translate an existing label or leave an alphanumeric club code unmodified.
    func display(_ stored: String) -> String {
        CopyKey(rawValue: stored).map(text) ?? stored
    }

    /// System errors can use a different language from the app. Keep the original
    /// diagnostic in the model while presenting a localized recovery instruction.
    func message(_ stored: String) -> String {
        text(CopyKey(rawValue: stored) ?? .genericError)
    }

    func format(_ key: CopyKey, _ values: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: values)
    }

    func shots(_ count: Int) -> String {
        count == 1 ? text(.oneShot) : format(.shotCount, count)
    }

    func frames(_ count: Int, tracked: Bool = false) -> String {
        count == 1 ? text(tracked ? .trackedOne : .oneFrame) : format(tracked ? .tracked : .frameCount, count)
    }

    func text(_ key: CopyKey) -> String {
        func select(_ en: String, _ ja: String, _ ko: String) -> String {
            switch self {
            case .zhHant: return key.rawValue
            case .en: return en
            case .ja: return ja
            case .ko: return ko
            }
        }
        switch key {
        case .appTitle: return select("Fairway Notes", "ゴルフノート", "골프 노트")
        case .language: return select("Language", "言語", "언어")
        case .history: return select("Shot history", "練習記録", "연습 기록")
        case .practice: return select("Practice", "練習", "연습")
        case .recent: return select("Recent shots", "最近のショット", "최근 샷")
        case .shotCount: return select("%d shots", "全%d打", "총 %d회")
        case .oneShot: return select("1 shot", "全1打", "총 1회")
        case .all: return select("All", "すべて", "전체")
        case .other: return select("Other", "その他", "기타")
        case .filter: return select("Filter by club", "クラブで絞り込む", "클럽 필터")
        case .showAll: return select("View all", "すべて見る", "모두 보기")
        case .none: return select("No shots match this filter.", "条件に合う記録はありません。", "조건에 맞는 기록이 없습니다.")
        case .emptyLog:
            return select(
                "Your first shot will appear here for frame-by-frame replay.",
                "最初のショットを記録すると、ここでコマ送り再生できます。",
                "첫 샷을 기록하면 여기서 한 프레임씩 볼 수 있어요.")
        case .analyzing: return select("Tracking each frame", "フレームごとに追跡中", "프레임별 추적 중")
        case .cancel: return select("Cancel", "キャンセル", "취소")
        case .notice: return select("Practice notes", "練習のヒント", "연습 안내")
        case .ok: return select("OK", "閉じる", "확인")
        case .kicker: return select("PRACTICE   /   SANDBOX", "練習   /   シミュレーション", "연습   /   시뮬레이션")
        case .switchScene: return select("Choose a scenario", "シーンを選択", "시나리오 선택")
        case .chooseScene: return select("Choose from six scenarios", "タップして6種類から選択", "위에서 6가지 상황 중 선택")
        case .start: return select("Play and track", "再生して追跡", "재생 및 추적")
        case .club: return select("Club", "使用クラブ", "사용 클럽")
        case .camera: return select("Start recording", "撮影を開始", "촬영 시작")
        case .photos: return select("Photos", "写真から", "사진 앱")
        case .files: return select("Files", "ファイルから", "파일 앱")
        case .guide: return select("Recording and import tips", "撮影と読み込みのコツ", "촬영 및 가져오기 안내")
        case .tips:
            return select(
                "Mount your phone upright behind the ball. Keep the ball near the bottom center and the swing in view. Import one portrait shot at normal speed, up to 60 seconds. Clips stay on this device. Check who is visible and audible before sharing.",
                "スマホをボールの真後ろに縦向きで固定します。白球を画面下部の中央に置き、スイング全体を画面に収めます。読み込めるのは等速・縦向きで60秒以内の1打です。動画は端末に保存されます。共有前に映り込んだ人や音声を確認してください。",
                "휴대폰을 공 바로 뒤에 세로로 고정하세요. 흰 공은 화면 아래쪽 중앙에 놓고 스윙이 잘 보이도록 하세요. 60초 이내의 세로 영상에 한 번의 샷만 담아 원래 속도로 가져오세요. 영상은 기기에 저장됩니다. 공유하기 전에 영상 속 사람과 소리를 확인하세요.")
        case .cameraSource: return select("Live practice", "実打練習", "현장 연습")
        case .sandbox: return select("Sandbox", "シミュレーション", "시뮬레이션")
        case .imported: return select("Imported clip", "読み込み動画", "가져온 영상")
        case .straight: return select("Straight at night", "夜のストレート", "야간 직진")
        case .left: return select("Left shot", "左に出る球", "왼쪽으로 간 샷")
        case .right: return select("Right shot", "右に出る球", "오른쪽으로 간 샷")
        case .occlusion: return select("Brief occlusion", "一時的な遮り", "순간 가림")
        case .clutter: return select("White objects", "白い物の映り込み", "흰색 방해물")
        case .empty: return select("Whiff", "空振り", "헛스윙")
        case .frameCount: return select("%d frames", "%dコマ", "%d프레임")
        case .oneFrame: return select("1 frame", "1コマ", "1프레임")
        case .end: return select("End practice", "練習を終了", "연습 종료")
        case .preparing: return select("Preparing", "準備中", "준비 중")
        case .starting: return select("Starting camera", "カメラを起動中", "카메라 시작 중")
        case .ready: return select("Ready for a shot", "ショット待機中", "샷 대기 중")
        case .detected: return select("Shot detected", "ショット検出", "샷 감지됨")
        case .saving: return select("Saving", "保存中", "저장 중")
        case .settings: return select("Open Settings", "設定を開く", "설정 열기")
        case .retry: return select("Try again", "もう一度試す", "다시 시도")
        case .use60: return select("Switch to 60 fps", "60 fps に切り替える", "60 fps로 전환")
        case .cameraHint:
            return select(
                "Keep the phone upright. Center the ball in the circle. Wait for the ready signal after each shot saves.",
                "スマホを縦にして白球を下の円に合わせます。自動保存が終わり、待機中に戻ってから次の球を打ってください。",
                "휴대폰을 세워 아래 원에 흰 공을 맞추세요. 샷이 자동 저장되고 대기 표시가 나오면 다음 샷을 치세요.")
        case .target: return select("Aim line", "目標線", "목표선")
        case .back: return select("Back", "戻る", "뒤로")
        case .share: return select("Share original video", "元の動画を共有", "원본 영상 공유")
        case .delete: return select("Delete shot", "このショットを削除", "이 샷 삭제")
        case .dismissed: return select("Whiff · Not saved", "空振りを検出・保存なし", "헛스윙 감지 · 저장 안 함")
        case .tracked: return select("%d frames tracked", "%dコマ追跡", "%d프레임 추적")
        case .trackedOne: return select("1 frame tracked", "1コマ追跡", "1프레임 추적")
        case .frameNumber: return select("Frame %d / %d", "%d / %dコマ", "%d / %d프레임")
        case .seconds: return select("%+.3f s", "%+.3f 秒", "%+.3f초")
        case .goStart: return select("To start", "先頭へ", "처음으로")
        case .goImpact: return select("To impact", "打球時へ", "임팩트로")
        case .frameReplay: return select("Frame-by-frame replay", "コマ送り再生", "프레임별 재생")
        case .hideTrace: return select("Hide trajectory", "軌跡を隠す", "궤적 숨기기")
        case .showTrace: return select("Show trajectory", "軌跡を表示", "궤적 표시")
        case .previous: return select("Previous frame", "前のコマ", "이전 프레임")
        case .next: return select("Next frame", "次のコマ", "다음 프레임")
        case .pause: return select("Pause", "一時停止", "일시 정지")
        case .play: return select("Play", "再生", "재생")
        case .speed: return select("Playback speed", "再生速度", "재생 속도")
        case .traceNote:
            return select(
                "The red line shows tracked positions. Sharing sends the original clip.",
                "赤線は追跡できた軌跡です。共有するのは元の動画です。",
                "빨간 선은 추적한 위치입니다. 공유 시 원본 영상이 전송됩니다.")
        case .playError: return select("Unable to play this clip", "この動画を再生できません", "이 영상을 재생할 수 없습니다")
        case .confirmDelete:
            return select(
                "Delete this video and its tracking data from this device?",
                "この端末から動画と追跡データを削除しますか？",
                "기기에서 영상과 추적 기록을 삭제할까요?")
        case .volume: return select("Practice music and volume", "練習用BGMと音量", "연습 음악 및 음량")
        case .music: return select("Practice music", "練習用BGM", "연습 음악")
        case .soundOn: return select("Enable sound", "サウンドを有効にする", "소리 켜기")
        case .musicLevel: return select("Music", "BGM", "배경 음악")
        case .airLevel: return select("Forest Breeze", "森のそよ風", "숲속의 산들바람")
        case .audioError:
            return select(
                "Playback failed. Check your audio device and turn sound on again.",
                "再生できません。オーディオ機器を確認し、サウンドを再度オンにしてください。",
                "음악을 재생할 수 없습니다. 오디오 기기를 확인한 후 소리를 다시 켜세요.")
        case .audioNote:
            return select(
                "Wind and birds can play on their own. Audio pauses while filming or outside the app. It stays out of shared clips.",
                "風と鳥の声だけでも再生できます。撮影中やアプリを離れたときは停止します。共有動画に音は追加されません。",
                "바람과 새소리만 들을 수도 있어요. 촬영 중이거나 앱을 벗어나면 일시 정지되며 공유 영상에는 추가되지 않습니다.")
        case .tracks: return select("Soundtracks", "選曲", "곡 선택")
        case .done: return select("Done", "完了", "완료")
        case .morning: return select("Morning Green", "朝のグリーン", "아침의 그린")
        case .pulse: return select("Swing Rhythm", "スイングのリズム", "스윙 리듬")
        case .evening: return select("Dusk Fairway", "夕暮れのフェアウェイ", "노을빛 페어웨이")
        case .slow: return select("In Slow Motion", "スローモーション", "슬로 모션")
        case .terrace: return select("Clubhouse PM", "クラブハウスの午後", "클럽하우스의 오후")
        case .morningNote:
            return select(
                "Acoustic guitar and soft bass · Warm-up",
                "アコースティックギターとベース · 準備運動",
                "어쿠스틱 기타와 부드러운 베이스 · 준비 운동")
        case .pulseNote:
            return select(
                "Electric piano and light drums · Tempo",
                "エレピと軽いドラム · テンポ練習",
                "전자 피아노와 가벼운 드럼 · 리듬 연습")
        case .eveningNote:
            return select(
                "Synth and gentle pulse · Shot analysis",
                "シンセと穏やかな鼓動 · 弾道分析",
                "신시사이저와 잔잔한 박동 · 궤적 분석")
        case .slowNote: return select("Sparse strings · Slow replay", "余韻を残す弦楽器 · スロー再生", "여백이 있는 현악 · 느린 재생")
        case .terraceNote:
            return select(
                "Soft jazz and guitar · Session review",
                "ジャズとギター · 練習の振り返り",
                "부드러운 재즈와 기타 · 연습 돌아보기")
        case .skipped:
            return select(
                "Some records could not be opened. The rest are available.",
                "一部の記録を読み込めません。他の記録は利用できます。",
                "일부 기록을 불러올 수 없습니다. 다른 기록은 계속 사용할 수 있습니다.")
        case .falseAlarm:
            return select(
                "A practice swing was mistaken for a hit. No shot was saved.",
                "素振りをショットと誤認したため、保存しませんでした。",
                "빈 스윙을 실제 샷으로 잘못 감지하여 저장하지 않았습니다.")
        case .genericError:
            return select(
                "Could not finish. Check the file and available storage, then try again.",
                "処理できません。ファイルと空き容量を確認して再試行してください。",
                "작업을 완료할 수 없습니다. 파일과 저장 공간을 확인한 후 다시 시도하세요.")
        case .noVideo:
            return select(
                "Unable to read the video. Check the file and use the original clip.",
                "動画を読み込めません。ファイルを確認し、元の動画を使ってください。",
                "영상을 읽을 수 없습니다. 파일을 확인하고 원본 영상을 사용하세요.")
        case .portrait:
            return select(
                "Choose an uncropped portrait video of a shot.",
                "切り抜いていない縦向きのショット動画を選択してください。",
                "자르지 않은 세로 샷 영상을 선택하세요.")
        case .length:
            return select(
                "Trim to a single shot of up to 60 seconds, then import again.",
                "1打、60秒以内に切り取ってから再度読み込んでください。",
                "한 번의 샷만 담긴 60초 이하 영상으로 잘라 다시 가져오세요.")
        case .multipleHits:
            return select(
                "Multiple shots detected. Trim to a single shot and import again.",
                "複数のショットを検出しました。1打に切り取って再度読み込んでください。",
                "여러 샷이 감지되었습니다. 한 번의 샷만 남기고 다시 가져오세요.")
        case .transform:
            return select(
                "This clip is tilted or scaled. Export it in portrait at its original size before importing.",
                "傾きや拡大縮小があります。元のサイズの縦向き動画に書き出してから読み込んでください。",
                "영상이 기울어져 있거나 크기가 조정되었습니다. 원래 크기의 세로 영상으로 내보낸 후 가져오세요.")
        case .noHit:
            return select(
                "No shot detected. Keep the ball still near the bottom center before impact.",
                "ショットを検出できません。打つ前に静止した球を画面下部の中央付近に収めてください。",
                "샷이 감지되지 않았습니다. 치기 전에 멈춰 있는 공이 화면 아래쪽 중앙에 보이게 하세요.")
        case .badFrame:
            return select(
                "Could not process a frame. Try a standard HD video in SDR.",
                "フレームを処理できません。SDRの標準的なHD動画をお試しください。",
                "프레임을 처리할 수 없습니다. 일반 SDR 고화질 영상으로 시도하세요.")
        case .cameraUnavailable:
            return select(
                "No rear camera supports portrait recording.",
                "縦向き撮影に対応した背面カメラが見つかりません。",
                "세로 촬영을 지원하는 후면 카메라를 찾을 수 없습니다.")
        case .denied:
            return select(
                "Allow camera access in Settings, import a video, or try the sandbox.",
                "設定でカメラを許可してください。動画の読み込みやシミュレーションも利用できます。",
                "설정에서 카메라 접근을 허용하세요. 영상을 가져오거나 시뮬레이션을 사용할 수도 있습니다.")
        case .disk:
            return select(
                "Not enough storage. Free up space and try again.",
                "空き容量が不足しています。容量を確保して再試行してください。",
                "저장 공간이 부족합니다. 공간을 확보한 후 다시 시도하세요.")
        case .encoding:
            return select(
                "Video encoding failed. Close other apps or use a lower frame rate.",
                "動画をエンコードできません。他のアプリを閉じるか、フレームレートを下げてください。",
                "영상 인코딩에 실패했습니다. 다른 앱을 닫거나 프레임 속도를 낮춰 보세요.")
        case .hot:
            return select(
                "Recording paused because the phone is too hot. Let it cool down or try 60 fps.",
                "端末の温度が高いため撮影を停止しました。冷まして再試行するか、60 fps に切り替えてください。",
                "기기가 과열되어 촬영이 중단되었습니다. 식힌 후 다시 시도하거나 60 fps로 전환하세요.")
        case .interrupted:
            return select(
                "Camera interrupted. Check availability before restarting.",
                "カメラが中断されました。使用可能なことを確認して再開してください。",
                "카메라 연결이 끊겼습니다. 카메라를 사용할 수 있는지 확인한 후 다시 시작하세요.")
        case .expanded: return select("Expanded", "展開中", "펼쳐짐")
        case .collapsed: return select("Collapsed", "折りたたみ", "접힘")
        }
    }
}

// The app originally persisted several Traditional Chinese strings as identifiers.
// Matching those strings here keeps old JSON and active in-memory state readable.
enum CopyKey: String, CaseIterable {
    case appTitle = "球道筆記"
    case language = "語言"
    case history = "練習紀錄"
    case practice = "練習"
    case recent = "最近擊球"
    case shotCount = "共 %d 桿"
    case oneShot = "共 1 桿"
    case all = "全部"
    case other = "其他"
    case filter = "篩選球桿"
    case showAll = "查看全部"
    case none = "沒有符合條件的紀錄。"
    case emptyLog = "完成第一桿後，就能在這裡逐格回放。"
    case analyzing = "逐格追蹤中"
    case cancel = "取消"
    case notice = "練習提示"
    case ok = "知道了"
    case kicker = "練習   /   沙盒"
    case switchScene = "切換模擬場景"
    case chooseScene = "點選上方切換六種球況"
    case start = "播放並追蹤"
    case club = "本次球桿"
    case camera = "開始拍攝"
    case photos = "從相簿"
    case files = "從檔案"
    case guide = "拍攝與匯入說明"
    case tips = "手機直立固定在球的正後方，白球放在畫面下方中央，確認球與揮桿路徑清楚。匯入時選擇 60 秒內、僅一桿的原速直式影片。練習片段保存在此裝置，分享原片時請留意聲音及入鏡人員。"
    case cameraSource = "現場練習"
    case sandbox = "沙盒"
    case imported = "匯入影片"
    case straight = "夜間直球"
    case left = "左偏球"
    case right = "右偏球"
    case occlusion = "短暫遮擋"
    case clutter = "白色干擾物"
    case empty = "空揮"
    case frameCount = "%d 格"
    case oneFrame = "1 格"
    case end = "結束練習"
    case preparing = "準備中"
    case starting = "啟動相機"
    case ready = "等待擊球"
    case detected = "已偵測擊球"
    case saving = "儲存中"
    case settings = "開啟設定"
    case retry = "再試一次"
    case use60 = "改用 60 fps"
    case cameraHint = "保持手機直立，將白球對準下方圓圈。擊球後會自動存檔，請等待提示再繼續。"
    case target = "目標線"
    case back = "返回"
    case share = "分享原始影片"
    case delete = "刪除這一桿"
    case dismissed = "正確排除空揮 · 未存檔"
    case tracked = "追蹤 %d 格"
    case trackedOne = "追蹤 1 格"
    case frameNumber = "%d / %d 格"
    case seconds = "%+.3f 秒"
    case goStart = "回到開頭"
    case goImpact = "回到擊球"
    case frameReplay = "逐格回放"
    case hideTrace = "隱藏紅線"
    case showTrace = "顯示紅線"
    case previous = "上一格"
    case next = "下一格"
    case pause = "暫停"
    case play = "播放"
    case speed = "播放速度"
    case traceNote = "紅線僅標示影像中追蹤到的球。分享會匯出原片。"
    case playError = "無法播放這段影片"
    case confirmDelete = "移除此裝置上的影片與追蹤紀錄？"
    case volume = "練習配樂與音量"
    case music = "練習配樂"
    case soundOn = "開啟聲音"
    case musicLevel = "背景音樂"
    case airLevel = "林間微風"
    case audioError = "無法播放配樂，請確認音訊裝置後重新開啟聲音。"
    case audioNote = "可單獨播放風聲和鳥鳴。錄影或離開 App 時暫停，聲音不會加入匯出的影片。"
    case tracks = "情境音樂"
    case done = "完成"
    case morning = "晨光果嶺"
    case pulse = "揮桿節拍"
    case evening = "暮色球道"
    case slow = "慢鏡之間"
    case terrace = "會館午後"
    case morningNote = "木吉他與柔和低音 · 暖身"
    case pulseNote = "電鋼琴與輕鼓點 · 節奏練習"
    case eveningNote = "合成器與細緻脈動 · 彈道分析"
    case slowNote = "弦樂與留白 · 慢動作回放"
    case terraceNote = "輕爵士與吉他 · 練習回顧"
    case skipped = "部分練習紀錄無法讀取，其餘紀錄仍可使用。"
    case falseAlarm = "空揮測試出現誤報，這段影片不會存為擊球。"
    case genericError = "操作未完成。請檢查檔案與可用空間後再試。"
    case noVideo = "無法讀取影片。請確認檔案完整並使用原始影片。"
    case portrait = "請選擇直式、未裁切的擊球影片。"
    case length = "請裁剪為 60 秒以內的單次擊球，再重新匯入。"
    case multipleHits = "偵測到多次擊球，請裁成一桿後再匯入。"
    case transform = "影片有傾斜或縮放，請先轉存為直式原尺寸影片再匯入。"
    case noHit = "未偵測到擊球。請保留起球前的靜止畫面，並讓球靠近畫面下方中央。"
    case badFrame = "無法處理影格，請嘗試一般 SDR 高畫質影片。"
    case cameraUnavailable = "找不到支援直式錄影的後置相機。"
    case denied = "請到「設定」允許使用相機。也可以匯入影片或試用沙盒。"
    case disk = "儲存空間不足，請清出空間後再試。"
    case encoding = "影片編碼未完成。請關閉其他程式或降低錄影幀率再試。"
    case hot = "手機溫度過高，已暫停錄影。請降溫後再試，或改用 60 fps。"
    case interrupted = "相機連線中斷。請確認相機可用後再開始。"
    case expanded = "已展開"
    case collapsed = "已收合"
}
