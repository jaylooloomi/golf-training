# Android 0.2.0 驗收

驗收版本為 [a77323b 的 APK](https://github.com/jaylooloomi/golf-training/actions/runs/52366407495)，SHA-256 為 `06d7f5a264945f8be1615a8a76cdacbaea5ea18f5c94d049925282115d793950`。以同一份已簽署的安裝檔在 GitHub Actions 的 x86_64 模擬器測試，依截圖和系統紀錄判讀。

| 檢查 | 結果 |
|---|---|
| Android 11 CameraX | 已授權後鏡頭。完成預覽、錄影、停止、分析、回放與重啟後查詢。模擬相機空景無誤報。 |
| Android 11、13 匯入 | 相簿與檔案分別選取系統已索引的直球影片，兩版本均顯示 77 點。Android 11 用鍵盤確認選檔，Android 13 首輪畫面停在分析中，重測確認完成。 |
| Android 11 沙盒 | 直球、左曲、右曲、遮擋、干擾、空景依序為 77、66、76、68、77、0 點。 |
| Android 11 無效輸入 | 測試提供者傳入橫式、61 秒、三桿影片。三者出現不同原因，清除舊畫面且無多餘紀錄。 |
| Android 11 紀錄 | 匯入、重播、重啟、取消與確認刪除通過。 |
| Android 11 音軌 | 五首各與環境音同時播放，單獨環境音與靜音狀態正確。依 dumpsys media.player 判斷，未測喇叭音質。 |
| 程式回歸 | Flutter 8 項通過，包含四語按鈕位置。JNI 對 Swift 24 組通過，另重新核對既有 1,000 組與原始 30 組紀錄。 |

[相機與音訊測試](https://github.com/jaylooloomi/golf-training/actions/runs/52367672178) · [系統選檔](https://github.com/jaylooloomi/golf-training/actions/runs/52368680383) · [Android 13 重測](https://github.com/jaylooloomi/golf-training/actions/runs/52369652959)

真機的幀率、強逆光、發熱、權限拒絕與實際球路準確率仍待驗證。CameraX 不保證高幀率，拍攝時不錄音。
