# Fairway Lab · Android 練習版

[直接下載 Fairway 0.4 Lab 練習場 APK](https://github.com/jaylooloomi/golf-training/releases/download/v0.4.0-field.6/Fairway-0.4.0-field.apk)。此獨立測試版使用測試簽章與 `com.jaylooloomi.fairway.century` 套件名稱，版本碼為 6。

目前未固定簽章。[Android 建置](https://github.com/jaylooloomi/golf-training/actions/workflows/android.yml) 只產生 `Fairway-Test-UNSIGNED` 未簽章測試檔，不能直接安裝或更新。這與上方已發布的獨立測試版不同。適用 Android 7.0 以上，建議使用近期的 64 位元手機。

## 保留舊版資料

**尚有無法備份的資料時，請勿解除安裝或清除資料。** 下列範例針對 `com.jaylooloomi.fairway`，獨立測試版的套件名稱請改用 `com.jaylooloomi.fairway.century`。

1. 將相簿或檔案來源的原片另存到自己控制的離線位置。舊版若有「統計 → 匯出 CSV」，清除球桿篩選後匯出全部資料。逐筆核對 id、人工桿數與碼數，另記原片對應關係。CSV 沒有影片，也無法完整還原 JSON 或自動匯回。
2. 影片及標註在 App 私有的 `app_flutter/shots/<id>.mp4` 和 `<id>.mp4.json`。一般檔案管理器不能讀取。只在舊版允許 [run-as](https://android.googlesource.com/platform/system/core/+/refs/heads/main/run-as/run-as.cpp) 時，才可由裝置持有人在已授權的離線電腦上依下列方式備份。先結束錄影及儲存，完全退出 App。使用新空目錄及 Bash 或 Windows cmd.exe，避免舊版 PowerShell 重新編碼二進位資料。先單獨執行第一行，成功才進行後兩行。

```sh
adb shell run-as com.jaylooloomi.fairway ls app_flutter/shots
adb exec-out run-as com.jaylooloomi.fairway tar -cf - app_flutter/shots > fairway-shots.tar
tar -tf fairway-shots.tar
```

3. 在另一個空目錄解開備份並核對影片數、各片可播放、同編號 JSON 的標註正確，確認後才評估是否切換。新版可手動匯入影片，標註須依備份重填。舊版若為一般 release，即使用除錯憑證簽署，通常也不允許 `run-as`。若出現 `package not debuggable`，立即停止。此時沒有可靠方法從外部取出僅存在舊 App 的錄影與完整標註。沒有完整備份時，保留舊版。

## 第一桿

1. 確認目前版本及備份狀態。
2. 先點「沙盒 → 直球」，應顯示上升的紅色軌跡與白色觀測點。「空景」應顯示未偵測到擊球。切換 0.25× 和 1×，拖曳進度條確認球點與影片對齊。
3. 到練習場後，以腳架將後鏡頭固定於球的正後方，直式拍攝。白球置於畫面水平正中央、由頂部往下約 73% 的高度。保留至少一秒靜止開頭，拍一桿就停止。
4. 點「錄影」並允許相機權限。App 透過 CameraX 使用後鏡頭，不錄麥克風。對準綠圈後按紅鍵開始，再按方鍵停止，約 58 秒自動停止。錄影時請留在相機畫面。解析度與幀率依裝置而定。
5. 已有影片可點「匯入」再選「相簿」或「檔案」。建議直式 1080p、60 或 120 fps、一般 SDR，限單桿 60 秒。避免重新計時的慢動作影片。
6. 用「紀錄」重看或刪除已分析的本機副本。App 不主動上傳影片。實測時記下機型、光線、幀率和漏判時間，另保留相機原檔。軌跡為影像座標，尚未校正球速與距離。

## 本機重建未簽章測試檔

使用 Flutter 3.35.7、JDK 17、Android SDK 36、NDK 27.0.12077973 和 CMake 3.22.1。在 mobile 目錄執行以下命令，prepare.sh 會建立 Android 範本、放入 Kotlin 通道並同步共用音樂和影片。

```sh
bash prepare.sh
flutter analyze lib test
flutter test
flutter build apk --release
```

從專案根目錄執行 `bash tests/android/check.sh` 可在 Linux 上比對 Swift 與 Android JNI，需完整 JDK、JAVA_HOME、Swift、PyAV、NumPy。測試採同一批影片、四個旋轉方向與每列 16 位元組填充，要求事件數相同、觀測影格相同、位置誤差小於一像素。此測試使用軟體解碼，不涵蓋 MediaCodec、相機、實際回放或機型差異。
