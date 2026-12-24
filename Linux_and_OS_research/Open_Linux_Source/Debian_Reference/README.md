# Debian 參考手冊｜繁體中文版

先學會檢查一台 Debian 主機的套件、服務與網路狀態，再依實際遇到的問題查閱各章。

## 出處

本機收錄 Debian 文件專案的《Debian 參考手冊》繁體中文版，第 **2.156 版**，共 276 頁。作者為 Osamu Aoki（青木修）。

[開啟本機 PDF](debian-reference.zh-tw.pdf) · [官方繁中目錄](https://www.debian.org/doc/manuals/debian-reference/index.zh-tw.html) · [官方 PDF](https://www.debian.org/doc/manuals/debian-reference/debian-reference.zh-tw.pdf)

## 建議閱讀順序

1. **第 1 章｜GNU/Linux 教學。** 從一般使用者的家目錄開始，認識檔案路徑、權限與 shell。若還不熟悉管線與重新導向，可先讀 [The Linux Command Line](../The_Linux_Command_Line/README.md) 第 1–10 章。
2. **第 2 章｜套件管理。** 先用 `apt show` 查詢套件資訊，再用 `dpkg -S /usr/bin/ls` 查出哪個套件提供 `ls`。建置時若缺少工具，就能從檔名追到套件名稱。
3. **第 3、4 章｜系統初始化與權限。** 挑一個服務，查它何時啟動、用哪個帳號執行，以及該帳號能讀寫哪些檔案。
4. **第 5、6 章｜網路設定與應用。** 主機連不上開發板時，依序查網路介面、IP 位址、路由，再檢查 SSH 等應用服務。
5. **第 9、10、12 章｜系統管理與開發。** 依需要查程序管理、資料備份與開發工具。準備交叉編譯環境時，可搭配 [Buildroot 手冊](../Buildroot/README.md) 或 [Yocto 文件](../Yocto/README.md)的主機需求。

第 7 章可在設定圖形桌面時查閱，第 8 章可用來處理語系和編碼，第 11 章則適合查資料格式轉換。

[回教材總目錄](../README.md)
