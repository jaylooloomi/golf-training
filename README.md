# 球道筆記 · Golf Training

一支固定在球後方的 iPhone，從影片追蹤白球離開球座後的路線。專案包含 iOS 測試版、可重播的合成練習場、逐格評分工具和六個互動範例。

**目前進度**　沙盒 1,000 段批次測試及最後 30 段獨立驗收均通過。第 28 段起飛時漏追一格。真實球場與彈道儀對照測試尚未完成。[驗收報告](reports/README.md) · [開發計畫](plan.md) · [iPhone 建置](ios/README.md)

**架設提醒**　請讓強光避開預計球路。另做的逆光壓力測試中，強光居中時通過 29/50 段，移至左側和右側時各通過 50/50 段。[觀看對照影片](reports/backlight.mp4) · [光線與機位校正報告](reports/conditions.md)

![沙盒回放，可切換真值、追蹤點與誤差](reports/viewer.png)

## 練習配樂

首次開啟為靜音。點首頁或回放頁的喇叭，選擇五首情境音樂，並分別調整配樂與練習場風聲。預設組合為〈晨光果嶺〉和〈林間微風〉。拍攝時暫停播放，匯出影片保留原音。[五位評審的試聽結果](reports/music.md)

## 先看六種球路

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
make batch
make final
make parity
python3 tests/publish_report.py
~~~

| 指令 | 檢查內容 |
| --- | --- |
| `make test` | 物理、投影、重現性、真值隔離、殘影、連續擊球、240 fps 掉格及評分邊界 |
| `make smoke` | 20 段基本影片 |
| `make batch` | 600 段開發、200 段驗證及 200 段保留測試。分組評分，不混用種子 |
| `make final` | 30 段全新全高清彩色影片，每一段須通過 [驗收規格](evaluation/protocol.md) |
| `make parity` | 將相同解碼影格交給 iOS 專案的 Tracker.swift、Timeline.swift 及 C++，比較事件、時間和球心，另測 90° 旋轉 |
| `make demo` | 重新輸出六個範例及網頁資料，會更新專案內的示範影片 |

影片、真值、預測和報告分別寫入 `runs/<組別>-<起始種子>/<序號>/` 與該組根目錄。重跑會另存上一份資料。只分析一段直式影片可用 `python3 -m evaluation.predict path/to/clip.mp4`，需先執行 `make`。桌面命令列直接處理已轉正的直式像素，iOS 另支援旋轉中繼資料。

修改演算法後，請保留之前的失敗紀錄。可用 `python3 -m evaluation.run batch --revision 1` 和 `python3 -m evaluation.run final --revision 1` 取得下一組保留與驗收種子，接著執行 `make parity PARITY_DIR=runs/final-140000` 及 `python3 tests/publish_report.py --revision 1`。原始影像生成參數與可見性定義見 [沙盒說明](sandbox/README.md)。
