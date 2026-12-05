# MacKeys

Windows 上使用 macOS 快捷鍵習慣的 AHK v2 小工具，提供設定視窗、程式偏好與自訂規則。

## 使用

發布包只包含 `MacKeysSetup.exe`。開啟它會立即啟用已儲存的改鍵並顯示設定。不需要另外安裝 AutoHotkey 或 .NET。

設定視窗會顯示目前狀態。「儲存並套用」會儲存設定，並更新已啟用的改鍵。關閉設定視窗不會停止改鍵。

在右下角的 MacKeys 系統匣圖示按右鍵，可啟用或停用改鍵、開啟設定，或結束 MacKeys。使用 EXE 版時，選「登入時啟動」即可切換 Windows 登入時是否自動啟用改鍵；勾選狀態會反映 Startup 資料夾中的 MacKeys 項目。若控制器正從該項目執行，關閉時會將程式移到 MacKeys 自己的資料夾，讓系統匣和設定繼續使用。要更新舊的開機啟動副本，請先關閉再開啟此選項。

系統匣的「開啟設定」只開啟設定，不會啟用已暫停的改鍵。

目前為 Windows x64 試用版，EXE 尚未簽章，真實程式與鍵盤行為仍需實測。

## 設定

設定檔位於 `%APPDATA%\MacKeymap-AHK\config.json`。
首次啟動可複製舊版的版本 3 設定，不覆寫舊檔，且預設暫停。

## 開發文件

下載工具、目錄結構、預覽、測試與打包方式見 [開發指南](DEVELOPMENT.md)。
發布包的使用說明來源為 [RELEASE.txt](RELEASE.txt)。

## 授權

第三方來源與授權資訊見 [THIRD-PARTY.txt](THIRD-PARTY.txt)。
AutoHotkey 授權原文隨工具下載，打包時附於 `licenses/license.txt`；
JSON 函式庫的 MIT 授權保留在 [JSON-LICENSE](ahk/lib/JSON-LICENSE)。

MacKeys 自有程式碼尚未指定授權；第三方授權不代表本專案的授權。
