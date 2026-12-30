# Fairway Lab · Android 練習版

適用 Android 7.0 以上，建議使用近期的 64 位元手機。雲端只有 `Fairway-Android` 是經固定憑證核對的新版成品。`Fairway-Test-UNSIGNED` 是未簽章測試檔，不能用來更新。舊工作即使成品同名，也可能使用臨時憑證。

## 第一次切換與保留資料

**先保留舊版。尚有無法備份的資料時，請勿解除安裝或清除資料。** [Android 解除安裝會清除應用程式專屬檔案](https://developer.android.com/training/data-storage/app-specific)。同套件換不同簽章通常無法直接更新。先依下方指令比對舊 APK 與新 APK 的指紋。沒有舊 APK 或無法確認來源時，先視為不相容。

1. 將相簿或檔案來源的原片另存到自己控制的離線位置。舊版若有「統計 → 匯出 CSV」，清除球桿篩選後匯出全部資料。逐筆核對 id、人工桿數與碼數，另記原片對應關係。CSV 沒有影片，也無法完整還原 JSON 或自動匯回。
2. 影片及標註在 App 私有的 `app_flutter/shots/<id>.mp4` 和 `<id>.mp4.json`。一般檔案管理器不能讀取。只在舊版允許 [run-as](https://android.googlesource.com/platform/system/core/+/refs/heads/main/run-as/run-as.cpp) 時，才可由裝置持有人在已授權的離線電腦上依下列方式備份。先結束錄影及儲存，完全退出 App。使用新空目錄及 Bash 或 Windows cmd.exe，避免舊版 PowerShell 重新編碼二進位資料。先單獨執行第一行，成功才進行後兩行。

```sh
adb shell run-as com.jaylooloomi.fairway ls app_flutter/shots
adb exec-out run-as com.jaylooloomi.fairway tar -cf - app_flutter/shots > fairway-shots.tar
tar -tf fairway-shots.tar
```

3. 在另一個空目錄解開備份並核對影片數、各片可播放、同編號 JSON 的標註正確，確認後才評估是否切換。新版可手動匯入影片，標註須依備份重填。舊版若為一般 release，即使用除錯憑證簽署，通常也不允許 `run-as`。若出現 `package not debuggable`，立即停止。此時沒有可靠方法從外部取出僅存在舊 App 的錄影與完整標註。若仍持有原簽章，可以另做同簽章的匯出版本。沒有原簽章且無完整備份時，保留舊版。

## 固定簽章設定（由金鑰持有人執行一次）

使用可信任的離線工作目錄，放在 Git 儲存庫及雲端同步範圍之外。若已有要沿用的金鑰，先核對憑證，不要重建。以下為新建 PKCS12 的 Bash 範例，使用 JDK 17。密碼由互動提示輸入，金鑰與容器使用同一密碼。憑證的識別欄位會公開，避免填入個資。

```bash
umask 077
test ! -e fairway-release.p12 && keytool -genkeypair -storetype PKCS12 -keystore fairway-release.p12 -alias fairway -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=Fairway Android"
keytool -list -v -keystore fairway-release.p12 -alias fairway
```

記下 SHA-256 憑證指紋。**由主人選定備份位置**，另保留一份加密金鑰備份，密碼分開保管。從備份執行同一個 `keytool -list` 核對可讀取及指紋一致。備份完成且位置已確認才繼續。不得將金鑰、Base64、密碼貼到對話、日誌、PR、Git、成品或其他服務。

**若 GitHub 環境無法設定必要審核人，請勿存入金鑰或密碼。** 工作流程中的 `if` 只限制該工作。有寫入權限的人仍可另寫工作引用同一環境，因此必須先在 GitHub 專案 **Settings → Environments → android-release** 設好以下保護，再存入任何簽章秘密。

1. 在 **Deployment branches and tags** 選擇指定分支及標籤，只新增 `main` 和合併前驗收使用的 `feature/field-lab-03` 兩條分支規則，不允許任何標籤。
2. 啟用 **Required reviewers**，指定可信任的審核人。核准前須核對提交、工作流程和待簽署成品。此環境只供簽署，工作設定 `deployment: false`。詳見 [GitHub 環境保護文件](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)。

**PR #1 合併後**，從 `.github/workflows/android.yml` 的 `sign` 條件及 GitHub `android-release` 環境的分支允許名單同時移除 `feature/field-lab-03`，兩處都只保留 `main`。

| 位置 | 名稱 | 用途 |
| --- | --- | --- |
| Environment secrets | `ANDROID_KEYSTORE_BASE64` | PKCS12 的單行 Base64 |
| Environment secrets | `ANDROID_STORE_PASSWORD` | 金鑰與容器共用的密碼 |
| Environment variables | `ANDROID_CERT_SHA256` | 上述公開指紋，可含冒號，勿含 SHA256 標籤 |
| Settings → Secrets and variables → Actions → Variables | `ANDROID_SIGNING_ENABLED` | 前三項完成後才設為 `true` |

金鑰持有人可在已登入且確認目標的 GitHub CLI 執行以下 Bash 指令，直接送入指定環境的 [GitHub 加密設定](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets)。關閉終端錄製、除錯追蹤及剪貼簿同步，勿單獨執行管線左側。最後一行依提示輸入密碼。

```bash
set -o pipefail
openssl base64 -A -in fairway-release.p12 | gh secret set ANDROID_KEYSTORE_BASE64 --repo jaylooloomi/golf-training --env android-release
gh secret set ANDROID_STORE_PASSWORD --repo jaylooloomi/golf-training --env android-release
```

## 建置與核對

[Android field test](https://github.com/jaylooloomi/golf-training/actions/workflows/android.yml) 可用 Run workflow 選取指定分支。編譯工作只產生未簽章檔案。簽章工作限原倉庫允許分支的 push 或 workflow_dispatch，未啟用時跳過。啟用後缺少設定、憑證不符或驗證失敗都不發布正式 APK。外部 PR 不會觸發簽章。正式金鑰僅在獨立 runner 的簽署步驟短暫解碼，不交給 Flutter、Gradle、快取或原始碼腳本。

在相同分支連續發起兩次**新工作**。分別下載兩份正式成品，解壓至 first 和 second。使用 Android SDK Build Tools 36.0.0 的 [apksigner](https://developer.android.com/tools/apksigner) 與 aapt 核對。

```bash
for apk in first/app-release.apk second/app-release.apk; do
  apksigner verify --verbose --print-certs "$apk" || exit 1
  aapt dump badging "$apk" | grep '^package:'
done
```

兩份憑證 SHA-256 均須等於原始指紋，套件均為 `com.jaylooloomi.fairway`，後份 versionCode 必須較大。雲端計算式為 `GITHUB_RUN_NUMBER × 100 + GITHUB_RUN_ATTEMPT`，每個新工作遞增，重試上限 99。不得用舊工作重跑取代新版本。這是[同簽章更新](https://developer.android.com/studio/publish/app-signing)的檔案檢查。另由 QA 在隔離測試裝置驗證覆蓋更新保留測試影片及標註。

## 第一桿

1. 確認目前版本及備份狀態。
2. 先點「沙盒 → 直球」，應顯示上升的紅色軌跡與白色觀測點。「空景」應顯示未偵測到擊球。切換 0.25× 和 1×，拖曳進度條確認球點與影片對齊。
3. 到練習場後，以腳架將後鏡頭固定於球的正後方，直式拍攝。白球置於畫面水平正中央、由頂部往下約 73% 的高度。保留至少一秒靜止開頭，拍一桿就停止。
4. 點「錄影」並允許相機權限。App 透過 CameraX 使用後鏡頭，不錄麥克風。對準綠圈後按紅鍵開始，再按方鍵停止，約 58 秒自動停止。錄影時請留在相機畫面。解析度與幀率依裝置而定。
5. 已有影片可點「匯入」再選「相簿」或「檔案」。建議直式 1080p、60 或 120 fps、一般 SDR，限單桿 60 秒。避免重新計時的慢動作影片。
6. 用「紀錄」重看或刪除本機影片（含錄影已保存、分析失敗的片段）。App 不主動上傳影片。實測時記下機型、光線、幀率和漏判時間，另保留相機原檔。軌跡為影像座標，尚未校正球速與距離。

### 錄影已保存但未能回放

若看到「原片已保存」，先確認球桿和場景，再從「紀錄」點選對應時間的影片。這會重新分析並嘗試回放，支援同一片段多桿。首次分析沒留下標註時，重試採用當下設定，裝置和來源依舊檔規則處理。未完成複製或沒有內容的影片不會出現在紀錄。相簿匯入失敗仍會清除未完成的副本。

這項保護從相機交回影片並成功複製後開始，不能保證相機錄製中斷、儲存空間耗盡或錄製途中退出時有片可用。[測試範圍與下一輪驗收](../reports/camera-retention.md)

## 本機重建未簽章測試檔

使用 Flutter 3.35.7、JDK 17、Android SDK 36、NDK 27.0.12077973 和 CMake 3.22.1。在 mobile 目錄執行以下命令，prepare.sh 會建立 Android 範本、放入 Kotlin 通道並同步共用音樂和影片。

```sh
bash prepare.sh
flutter analyze lib test
flutter test
flutter build apk --release --build-number=4
```

從專案根目錄執行 `bash tests/android/check.sh` 可在 Linux 上比對 Swift 與 Android JNI，需完整 JDK、JAVA_HOME、Swift、PyAV、NumPy。測試採同一批影片、四個旋轉方向與每列 16 位元組填充，要求事件數相同、觀測影格相同、位置誤差小於一像素。此測試使用軟體解碼，不涵蓋 MediaCodec、相機、實際回放或機型差異。
