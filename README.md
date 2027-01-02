# 球道筆記 · Golf Training

**[下載 Android APK · Fairway 0.4.0 練習場測試版](https://github.com/jaylooloomi/golf-training/releases/download/v0.4.0-field.6/Fairway-0.4.0-field.apk)**　[版本說明](https://github.com/jaylooloomi/golf-training/releases/tag/v0.4.0-field.6) · [SHA-256](https://github.com/jaylooloomi/golf-training/releases/download/v0.4.0-field.6/Fairway-0.4.0-field.apk.sha256) · [MIT 授權](LICENSE)

適用 Android 7.0 以上。用手機下載後開啟 APK，依系統提示允許本次安裝。開啟 **Fairway 0.4 Lab**，先在「沙盒」試播範例，再到「練習」開啟百桿長錄。

把手機固定在球後方，錄下擊球過程。球道筆記會從影片追蹤白球離開球座後的路線，讓你逐桿回放。專案包含 Android 與 iOS 測試版、合成練習場、逐格評分工具和六個互動範例。

[Android 建置與安裝](mobile/README.md) · [Android 建置紀錄](https://github.com/jaylooloomi/golf-training/actions/workflows/android.yml) · [練習場操作說明](mobile/FIELD.md)

## Android 0.4 · 百桿長錄

| 首頁 · 今日進度 | 練習 · 百桿長錄 | 統計 · 球路分布 |
| :---: | :---: | :---: |
| ![首頁顯示今日已偵測 100 桿](reports/android-04/today.png) | ![練習頁已開啟多桿模式和百桿長錄](reports/android-04/practice.png) | ![統計頁顯示球路水平位移分布及匯出 CSV 按鈕](reports/android-04/stats.png) |

**檢視原圖**　[首頁](reports/android-04/today.png) · [百桿長錄設定](reports/android-04/practice.png) · [擊球統計](reports/android-04/stats.png)

> 截圖來自 Flutter 測試環境，使用 100 桿沙盒範例資料。統計圖呈現白球在畫面中的水平位移，無法據此判定實際落點。

### 第一次錄製百桿練習

1. 點右上角的四格圖示，進入「練習」並開啟「百桿長錄」。多桿模式會一起開啟，分段連拍會關閉。
2. 固定手機，按下紅色錄影鍵，確認計時器開始後再揮桿。保持 App 在前景並預留儲存空間。
3. 打完按停止，等整段影片分析完成後即可逐桿回放。單次錄影接近 60 分鐘時會自動停止，過熱或空間不足也可能提早結束。

Android 11 模擬器測試中，30 次單桿短片分析最慢 2.061 秒。180 秒的連續影片辨識出 100 桿，整段分析耗時 31.07 秒。[查看測試條件與完整結果](reports/century.md)

**已有舊版？** 頁首 APK 使用測試簽章，套件為 `com.jaylooloomi.fairway.century`，與正式套件分開儲存資料。若系統提示簽章不相容，請保留舊版並先閱讀[備份指南](mobile/README.md)。

## 沙盒與驗收

**目前進度**　沙盒 1,000 段批次測試及最後 30 段獨立驗收均通過。第 28 段起飛時漏追一格。真實球場與彈道儀對照測試尚未完成。[驗收報告](reports/README.md) · [開發計畫](plan.md) · [iPhone 建置](ios/README.md)

**直射逆光**　同一批 50 段影片從 29 段通過提升至 50 段。1,082 個可評分影格中漏追 4 格。[觀看修正前後對照](reports/backlight.mp4) · [光線與機位校正報告](reports/conditions.md)

**切換語言**　點地球圖示選擇繁體中文、English、日本語或 한국어。iPhone 和瀏覽器各自記住選擇。按鈕與圖示有固定的顯示空間，選擇語言時保留球路、播放進度和配樂。相機權限、分享及相簿等系統介面遵循 iOS 語言設定。

![沙盒回放，可切換真值、追蹤點與誤差](reports/viewer.png)

## 練習配樂

首次開啟為靜音。點首頁或回放頁的喇叭，選擇五首情境音樂，並分別調整配樂與練習場風聲。預設組合為〈晨光果嶺〉和〈林間微風〉。拍攝時暫停播放，匯出影片保留原音。[五位評審的試聽結果](reports/music.md)

## 先看六種球路

選擇左曲球，按「最大偏差」即可跳到第 82 格，同時顯示追蹤線和模擬真值。這只比較擊球後 0.5 秒內可見且有預測的球心，漏追另計。空揮沒有可比較的球心，不顯示此按鈕。

載入途中按播放會在影片就緒後開始，再按一次可取消。若載入失敗，可按「重新載入」重試同一段。播放器會在缺少影片時隱藏軌跡，評分仍是已儲存的沙盒結果。[驗收與下一輪工作](reports/replay-review.md)

下載整個專案後，在根目錄執行下列指令，用瀏覽器開啟 [本機回放](http://127.0.0.1:8080/)。

~~~sh
python3 -m http.server 8080 --bind 127.0.0.1 --directory viewer
~~~

選「短暫遮擋」，打開「真值球心」，用 ← → 逐格檢查球通過橫樑的前後位置。紅線代表已追蹤到的路徑，綠點由模擬器獨立提供。空白鍵播放或暫停。「空揮」可用來檢查誤報。網頁會載入預先完成的分析結果。要產生一份可攜的單檔回放，可執行 `python3 viewer/standalone.py GolfLab.html`。

## iPhone 測試版

在 Mac 用 Xcode 開啟 [GolfTraining.xcodeproj](ios/GolfTraining.xcodeproj)，保留同層專案目錄結構，讓 Xcode 找到共用 C++ 追蹤核心和影片。選擇 GolfTraining scheme 和 iOS 17 以上的模擬器或已簽署的實機。App 會自行解碼並追蹤影片，無需伺服器。

- **沙盒與匯入**　可分析內建影片或自己的直式短片。請保留擊球前一小段清楚靜止的白球畫面。
- **現場練習**　固定腳架，對準目標線，將白球置於畫面下方圓圈。相機偵測球離開球座後保留前後片段。實際幀率由裝置決定。
- **回放**　逐格或慢速檢查軌跡，依球桿篩選紀錄，匯出原始影片或刪除紀錄。資料預設保留在裝置上。
- **量測限制**　真實拍攝未校正前，App 只顯示影像追蹤結果。網頁的初速、發射角與飛行距離為已知相機幾何下的離線研究估算。單一後方鏡頭存在深度歧義，相近的畫面可以對應不同球速。

## 重跑驗收

已測環境為 Linux x86_64、Python 3.12、C++17、Swift 6.0.3。需要 make、Python venv 及支援 libx264 的 PyAV。Swift 只用於交叉驗證，iOS 介面和相機仍需要 Xcode 與 Apple SDK。

~~~sh
python3 -m venv .venv
. .venv/bin/activate
python3 -m pip install -r requirements.txt
make test
make smoke
python3 -m evaluation.run batch --revision 1
python3 tests/backlight.py
make final
make parity
python3 -m evaluation.run final --revision 1
make parity PARITY_DIR=runs/final-140000
python3 tests/publish_report.py --revision 1 --recheck-original
python3 tests/calibration_sensitivity.py
make check-swift
~~~

| 指令 | 檢查內容 |
| --- | --- |
| `make test` | 物理、投影、重現性、真值隔離、殘影、連續擊球、240 fps 掉格及評分邊界 |
| `make smoke` | 20 段基本影片 |
| `make batch` | 600 段開發、200 段驗證及 200 段保留測試。分組評分，不混用種子 |
| `make final` | 重跑原始 30 段全高清彩色影片，每一段須通過 [驗收規格](evaluation/protocol.md) |
| `make parity` | 將相同解碼影格交給 iOS 專案的 Tracker.swift、Timeline.swift 及 C++，比較事件、時間和球心，另測 90° 旋轉 |
| `make demo` | 重新輸出六個範例及網頁資料，會更新專案內的示範影片 |

影片、真值、預測和報告分別寫入 `runs/<組別>-<起始種子>/<序號>/` 與該組根目錄。重跑會另存上一份資料。只分析一段直式影片可用 `python3 -m evaluation.predict path/to/clip.mp4`，需先執行 `make`。桌面命令列直接處理已轉正的直式像素，iOS 另支援旋轉中繼資料。

此版以 `--revision 1` 另取保留組及全新 30 段驗收影片，另存 [新組報告](reports/final-fresh.json)。[原組報告](reports/final.json) 沿用種子 40000 到 40029。[固定影片清單](tests/fixtures/replay-hashes.json) 保存修正前的 50 段強逆光和原始 30 段的 SHA-256，重跑時會比對。若再改動追蹤器，請保留歷次結果並使用下一組未參與開發的種子。原始生成參數與可見性定義見 [沙盒說明](sandbox/README.md)。

網頁排版測試使用 Playwright 與 Chromium。安裝方式見 [測試腳本](tests/viewer_languages.py)，在專案根目錄執行 `python3 tests/viewer_languages.py`。iPhone 介面測試使用 Xcode 的 ⌘U，比對切換語言前後的控制項位置和尺寸。

## TestFlight

[Apple 開發者帳號、簽署與內部測試逐步指南](TESTFLIGHT.md)

## 開源授權

球道筆記的原創程式碼與隨附文件採用 [MIT License](LICENSE)。你可以自行使用、修改、散布及商用。發行副本或包含本軟體實質部分的作品時，請保留版權聲明與 MIT 授權全文。軟體按現狀提供，不附保證。

第三方套件、SDK、字型及其他第三方素材各自適用原授權。重新發布 APK 或移植功能前，請一併確認相依元件的授權條件。
