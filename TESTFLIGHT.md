# 球道筆記 · 第一次上傳 TestFlight

目標是讓你在自己的 iPhone 上安裝內部測試版。GitHub 的 Mac 會編譯、簽署並上傳。每次發版都由你手動啟動。這個流程不會送交 App Store 審查，也不會自動邀請別人。

## 1　開通 Apple 開發者會員

1. 用已開啟雙重認證的 Apple 帳號登入 [Apple Developer](https://developer.apple.com/account/)。已在有效付費團隊內且有管理權限，可直接選該團隊。
2. 若尚未加入，從 [Enroll](https://developer.apple.com/programs/enroll/) 開始。個人開發選 Individual，完成身分驗證與年費付款。一般為每年 99 美元，依所在地顯示為準。等會員生效並接受待簽協議。
3. 在 Membership details 找到 **Team ID**，記下 10 碼。後面所有操作都要選同一個團隊。

## 2　註冊 App

1. 開啟 [Identifiers](https://developer.apple.com/account/resources/identifiers/list)，先搜尋已有項目。若沒有，按 ＋ → App IDs → App。Description 填 Fairway Notes，選 Explicit，Bundle ID 填 `com.jaylooloomi.GolfTraining`。確認後 Register。不需勾額外功能。
2. 前往 [App Store Connect](https://appstoreconnect.apple.com/apps) → Apps → ＋ → New App。選 iOS、名稱「球道筆記」、主要語言繁體中文、剛才的 Bundle ID，SKU 可填 `golf-training-ios-001`。按 Create。若已有相同 Bundle ID 的 App，沿用即可。
3. 如果名稱重複，可自行換顯示名稱。若 Bundle ID 已被其他團隊使用，先停在這一步，提供可用的新 ID，專案和發布腳本需同步修改。

## 3　建立 Apple Distribution 憑證

有現成可用的 Apple Distribution 憑證與對應私鑰時，直接匯出即可。不要撤銷其他專案使用中的憑證。以下操作請在自己的可信任電腦完成，檔案放在 Git 儲存庫之外。

### 使用 Mac

1. 開啟「鑰匙圈存取」→ 選單「鑰匙圈存取」→「憑證輔助程式」→「從憑證授權中心要求憑證」。填入信箱及一般名稱，選「儲存至磁碟」，產生 CSR。
2. 到 [Certificates](https://developer.apple.com/account/resources/certificates/list) → ＋ → **Apple Distribution**。上傳 CSR，下載 .cer，在剛才那台 Mac 上點兩下安裝。
3. 在登入鑰匙圈的「我的憑證」中找到 Apple Distribution，展開確認有私密金鑰。選取憑證連同私鑰，匯出為 `distribution.p12`，設定強密碼，保存在密碼管理器。只有 .cer 無法簽署。

### 使用 Windows 或 Linux

在有 OpenSSL 的 Linux 或 Windows WSL 終端機建立 CSR。依提示設定私鑰密碼與一般名稱。將 CSR 上傳到上述 Certificates 頁面並選 Apple Distribution。下載後將 .cer 放到同一個私人目錄並命名為 distribution.cer。

```bash
umask 077
openssl req -new -newkey rsa:2048 -keyout distribution.key -out request.certSigningRequest
# 下載 Apple 簽發的 .cer 後再執行以下兩行
openssl x509 -inform DER -in distribution.cer -out distribution.pem
openssl pkcs12 -export -inkey distribution.key -in distribution.pem -out distribution.p12
```

最後的 Export Password 就是下面要用的 CERT_PASSWORD。若使用 OpenSSL 3 且 macOS 匯入時出現 MAC verification failed，先檢查密碼，再嘗試在最後一行加入 `-legacy` 重新匯出。

## 4　建立描述檔

開啟 [Profiles](https://developer.apple.com/account/resources/profiles/list) → ＋ → Distribution → **App Store Connect**。選第 2 步的 App ID，再選第 3 步的 Apple Distribution 憑證。命名為 GolfTraining TestFlight，產生並下載為 `GolfTraining.mobileprovision`。TestFlight 不需登記 iPhone UDID。

## 5　建立上傳金鑰

在 [App Store Connect](https://appstoreconnect.apple.com/) → Users and Access → Integrations → App Store Connect API。若尚未開通，由 Account Holder 申請 API 存取。開啟 Team Keys，由帳號持有人或管理員按 ＋，名稱填 GolfTraining CI，選 Developer 角色用於上傳。記下 **Key ID** 和 **Issuer ID**。下載 .p8 並妥善備份，Apple 僅提供下載一次。團隊金鑰可能對其他 App 也有效，請限制 GitHub 發布權限。

## 6　把設定存入 GitHub

到 [專案 Environments](https://github.com/jaylooloomi/golf-training/settings/environments) → New environment → 名稱填小寫 `testflight`。Deployment branches and tags 選 Selected branches and tags，新增 branch 規則 `main`。如果方案支援，建議啟用 required reviewers。只允許可信任的人修改 main 和發布腳本。

在這個 Environment 的 **Environment variables** 新增三筆。

| Name | Value |
| --- | --- |
| TEAM_ID | Apple Developer 的 Team ID |
| ASC_KEY_ID | API 金鑰的 Key ID |
| ASC_ISSUER_ID | Team Keys 頁面的 Issuer ID，帶連字號 |

在同一頁的 **Environment secrets** 新增四筆。每筆分開儲存。

| Name | Secret |
| --- | --- |
| CERT_BASE64 | distribution.p12 的 Base64 |
| CERT_PASSWORD | 匯出 .p12 使用的密碼原文 |
| PROFILE_BASE64 | GolfTraining.mobileprovision 的 Base64 |
| ASC_KEY_BASE64 | AuthKey_你的KeyID.p8 的 Base64 |

Mac 在檔案所在目錄執行以下指令。**每次只跑一行**，貼到對應 Secret 並儲存後再跑下一行。第三行先換成實際檔名。

```bash
base64 < distribution.p12 | tr -d '\n' | pbcopy
base64 < GolfTraining.mobileprovision | tr -d '\n' | pbcopy
base64 < AuthKey_XXXXXXXXXX.p8 | tr -d '\n' | pbcopy
```

Windows PowerShell 可用 `[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\distribution.p12).Path)) | Set-Clipboard`，逐一替換檔名。Linux 可用 `base64 -w 0 distribution.p12 | xclip -selection clipboard`。完成後清除剪貼簿及其歷史。Base64 可直接還原，請勿使用線上轉碼網站、貼入聊天或存進 Git。

## 7　上傳和安裝

1. 打開 [TestFlight 工作流程](https://github.com/jaylooloomi/golf-training/actions/workflows/testflight.yml) → Run workflow，選 main。先不勾上傳測試 verify。此時 publish 顯示 skipped 是正常的。
2. 設定齊全後再執行一次，勾選 **Sign and upload to TestFlight (internal only)**。若設定審批，按 Review deployments 核准。流程使用版本 0.1.0，建置號由執行序號和重試次數組成。已上傳過較大號碼時需先調高版本或建置號。
3. 等 publish 成功，再到 App Store Connect → Apps → 球道筆記 → TestFlight 等待 Apple 處理。若看到 Missing Compliance，依 App 實際加密用途回答出口合規問題。
4. 在 Internal Testing 按 ＋ 建立自己的測試群組，Add Builds 選剛才的版本，再 Add Testers 選擇自己有此 App 存取權限的 App Store Connect 帳號。日後可為這個群組開啟自動分發。這個建置僅供內部測試。
5. 在 iOS 17 以上的 iPhone 安裝 [TestFlight](https://apps.apple.com/tw/app/testflight/id899247664)，接受邀請後按 Install。先播放內建影片，再允許相機並試拍。每個測試建置有效期最多 90 天。

## 遇到錯誤

- Missing testflight setting 表示名稱、內容或所在 Environment 有誤。
- No matching valid distribution identity 通常是 .p12 缺少私鑰或描述檔選到別張憑證。更新憑證時請同步更新描述檔。
- 驗證或上傳出現 401 或 403，請核對同團隊的 Issuer ID、Key ID、.p8、角色及待簽協議。
- 需要協助時提供失敗的 Actions 執行連結即可，請勿傳私鑰、密碼或驗證碼。
