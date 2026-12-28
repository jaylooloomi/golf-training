# 球道筆記 · iPhone 研究版

支援 iOS 17 以上、直式 iPhone 影片。紅線連接連續觀測到的球心，遇到失追會中斷。這版沒有經過實機量測驗證，介面不顯示球速、發射角或飛行碼數。

## 建置與啟動

保留整個儲存庫。Xcode 專案直接引用上層的 `tracking/tracker.cpp`、`tracking/tracker.h` 與 `viewer/` 內五段影片，其他一段在 `ios/Resources/Practice.mp4`。不需要產生專案或安裝套件。

1. 使用 Xcode 16 或更新版開啟 `ios/GolfTraining.xcodeproj`，選擇 **GolfTraining** 與一台 iPhone 模擬器，再按 ⌘R。
2. 首頁點選「夜間直球」旁的箭頭，可切換直球、左偏、右偏、短暫遮擋、白色干擾物與空揮。按「播放並追蹤」會透過 AVAssetReader 逐格讀取影片並實際呼叫追蹤核心。球路資料與答案不會打包進 App。
3. 預設以四分之一倍速播放。點影片暫停，滑動時間軸或按左右逐格鍵，切換紅線並試用「回到擊球」。左上角標示有觀測到球的影格數。空揮若正確排除可直接回放，且不建立擊球紀錄。
4. 實機測試時，在 **Signing & Capabilities** 選擇開發團隊，必要時更換 Bundle ID，選擇已配對且啟用開發者模式的 iPhone。高速相機與硬體編碼需在實機測試。

在儲存庫根目錄執行未簽名建置檢查。

```bash
xcodebuild -project ios/GolfTraining.xcodeproj -scheme GolfTraining \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## 語言切換

首頁、練習紀錄、拍攝、回放與配樂面板都可點地球圖示切換「繁體中文」、「English」、「日本語」或「한국어」。初次開啟使用繁體中文，之後沿用上次選擇。切換語言時保留已選球桿、篩選、聲音設定與進行中的錄影或回放。

App 內的操作提示、錯誤、日期、標籤和 VoiceOver 文字跟隨這項偏好。iOS 依系統或系統設定中的 App 語言顯示相機權限提示、主畫面名稱及系統選擇器。這些系統文字不受 App 內的即時切換控制。相關文案位於 `Resources/*.lproj/InfoPlist.strings`。

## 練習配樂與環境音

點首頁或回放頁的喇叭，開啟聲音或點選曲名開始試聽。背景配樂與林間微風可獨立調音量，任一滑桿調到零可單獨停用。初次安裝靜音，選曲及音量儲存在裝置。音訊遵循 iPhone 靜音模式，拍攝及進入背景時暫停，回放時音樂不隨影片變速。詳見 [評選紀錄](../reports/music.md)。

## 實機取景

- 選球桿後按「開始拍攝」，允許相機權限。將手機直立固定在白球正後方，避開揮桿路徑。讓白球對準畫面下方圓圈，目標線朝向球道。圓圈是取景指引，追蹤器會自行尋找靜止球。
- 確認白球清楚可見，先靜置約一秒再揮桿。App 優先採用 1080p、120 fps，依裝置支援狀況改採 60 或 30 fps。螢幕顯示設定幀率，實際影格時間戳會逐格保存。
- 在相機回呼中分析全範圍 8-bit 亮度。VideoToolbox 以 H.264 保留最近約 0.6 秒及前一個關鍵影格，偵測到球後再保留約 1 秒。停止拍攝、切換至背景或相機中斷會清除尚未完成的緩衝區。請等候「等待擊球」再次出現後再打下一桿。
- 若編碼負荷過高可改用 60 fps。過熱時 App 會停止拍攝並提示降溫。低幀率、逆光、手持晃動、低對比或球被遮住，均可能造成漏追或誤觸發。
- 從「相簿」或「檔案」匯入原速直式單桿影片，長度上限 60 秒。建議使用 1080p SDR，保留靜止球畫面。鏡頭特殊裁切、HDR、變速與非直角旋轉的素材尚未驗證。

## 資料處理

練習紀錄保存在 App 的 Application Support/Practice，每桿一個 UUID 目錄，包含原始影片和 `shot.json`。程式會排除此目錄的裝置備份，不會主動上傳。分享鍵只匯出原始影片，不含軌跡。相機模式不錄音，匯入影片原本的音訊與附帶資訊會保留。回放頁刪除會移除 App 內副本及紀錄，不會改動使用者原始檔案。剩餘容量不足 100 MB 時限制新錄影與匯入，仍可讀取和刪除已有紀錄。

## 驗證項目

在專案根目錄使用 Swift 工具鏈可獨立執行跨平台測試。

```bash
mkdir -p .build
swiftc ios/GolfTraining/Timeline.swift ios/GolfTraining/Storage.swift ios/GolfTraining/ListeningOptions.swift ios/GolfTraining/Localization.swift ios/Tests/main.swift -o .build/check-timeline
.build/check-timeline
swiftc -frontend -parse ios/GolfTraining/*.swift
swiftc -typecheck -import-objc-header ios/GolfTraining/Bridge.h \
  ios/GolfTraining/Timeline.swift ios/GolfTraining/Tracker.swift
```

`Tests/main.swift` 使用時間戳與關鍵影格標記測試連續兩次擊球的錄影切點、重複時間戳拒絕、掉格後的逐格定位、JSON 還原與含記憶體填充的 90 度旋轉。測試也會核對四種語言的偏好儲存、錯誤訊息、數字格式與舊紀錄的名稱轉換。共用 Swift／C++ 追蹤結果由上層 `make parity` 比對。這些測試不涵蓋 iOS 系統解碼器、相機、硬體編碼器或 SwiftUI 互動。

在 Mac 上可執行 `make check-swift check-apple`，測試設定與儲存邏輯，並透過 AVFoundation 讀取六段內建影片，以沙盒真值評分。

在 Xcode 選擇 iPhone 模擬器後按 ⌘U，可在 App 裡執行 `GolfTrainingTests`。GitHub Actions 也會在更新 iOS 程式或測試素材時執行這組測試。

- 逐段分析六段影片，核對球心及擊球時間，重讀並刪除測試紀錄，確認空揮不留紀錄。只有 XCTest 套件會載入 `viewer/data.js` 的答案。
- 在 320 與 390 點寬的首頁和回放頁依序切換繁中、英、日、韓，再切回繁中。每頁各量測 12 個元件，位置與尺寸容許差為 0.5 點。
- 讀取五首配樂及環境音，檢查解碼長度與音量峰值。
- 匯入損壞的影片，確認 App 回報錯誤、清除暫存且不新增紀錄。
- 用模擬事件檢查權限拒絕、錄影中斷後重啟，以及先關閉相機、後完成存檔的情況。前一輪的錯誤仍會提示，但不應中斷下一輪。

這組測試呼叫 App 的分析和儲存程式。畫面操作、喇叭輸出及相機仍需另外驗收。

實機驗收仍需逐項記錄機型、OS、設定及結果。

- [ ] 拍攝中切換語言，確認錄影不中斷且檔案完整。試用 VoiceOver、長文字與放大字體，確認按鈕可辨識、顯示正確，重開後仍保留偏好。
- [ ] 試聽五首曲目與環境音，確認靜音開關、音量記憶、來電、切換背景、拍攝暫停與匯出原音。
- [ ] 六段沙盒影片與桌面結果比對，確認直式、影片旋轉、擊球時刻及球心對齊。
- [ ] 分別匯入相簿及檔案，測試取消、無擊球、損壞、超時與權限拒絕。
- [ ] 連續錄影後回看每一桿，檢查第二段起始影格可解碼、前後錄影長度、聲音、球桿、重開後紀錄、篩選、刪除及分享。
- [ ] 量測 30 分鐘練習中的記憶體、掉格、溫度、處理時間與耗電。檢查空間不足、背景中斷、過熱提示及恢復。
- [ ] 依 `plan.md` 蒐集獨立真實影片與參考量測，分別報告成功率、漏報與誤報。TestFlight 發布需要開發者帳號與簽署設定。
