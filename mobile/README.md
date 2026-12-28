# Fairway Lab · Android 練習版

適用 Android 7.0 以上，建議使用近期的 64 位元手機。測試版使用 Flutter 範本的除錯金鑰簽署，每次雲端重建可能換金鑰。若出現簽章衝突，先備份原始影片再解除安裝，解除安裝會清除 App 內的紀錄。

## 安裝與第一桿

1. 在 [Android 建置](https://github.com/jaylooloomi/golf-training/actions/workflows/android.yml) 開啟成功的工作，下載 Fairway-Android 並解壓縮。用檔案管理器打開 app-release.apk，只為本次安裝允許此來源。
2. 先點「沙盒 → 直球」，應顯示上升的紅色軌跡與白色觀測點。「空景」應顯示未偵測到擊球。切換 0.25× 和 1×，拖曳進度條確認球點與影片對齊。
3. 到練習場後，以腳架將後鏡頭固定於球的正後方，直式拍攝。白球置於畫面水平正中央、由頂部往下約 73% 的高度。保留至少一秒靜止開頭，拍一桿就停止。
4. 點「錄影」並允許相機權限。App 透過 CameraX 使用後鏡頭，不錄麥克風。對準綠圈後按紅鍵開始，再按方鍵停止，約 58 秒自動停止。錄影時請留在相機畫面。解析度與幀率依裝置而定。
5. 已有影片可點「匯入」再選「相簿」或「檔案」。建議直式 1080p、60 或 120 fps、一般 SDR，限單桿 60 秒。避免重新計時的慢動作影片。
6. 用「紀錄」重看或刪除已分析的本機副本。App 不主動上傳影片。實測時記下機型、光線、幀率和漏判時間，另保留相機原檔。軌跡為影像座標，尚未校正球速與距離。

## 重建

使用 Flutter 3.35.7、JDK 17、Android SDK 36、NDK 27.0.12077973 和 CMake 3.22.1。在 mobile 目錄執行以下命令，prepare.sh 會建立 Android 範本、放入 Kotlin 通道並同步共用音樂和影片。

```sh
bash prepare.sh
flutter analyze lib test
flutter test
flutter build apk --release
```

從專案根目錄執行 `bash tests/android/check.sh` 可在 Linux 上比對 Swift 與 Android JNI，需完整 JDK、JAVA_HOME、Swift、PyAV、NumPy。測試採同一批影片、四個旋轉方向與每列 16 位元組填充，要求事件數相同、觀測影格相同、位置誤差小於一像素。此測試使用軟體解碼，不涵蓋 MediaCodec、相機、實際回放或機型差異。
