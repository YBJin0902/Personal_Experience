# The Linux Command Line｜Linux 命令列與 Bash 腳本

## 出處

教材來自 William Shotts 的 [LinuxCommand.org 官方書籍頁](https://linuxcommand.org/tlcl.php)。本機收錄英文網路第 7 版（Seventh Internet Edition，25.12A）的 597 頁 PDF 與配套範例腳本。

| 本機檔案 | 用途 | 作者提供的下載連結 |
| --- | --- | --- |
| [TLCL-25.12A.pdf](TLCL-25.12A.pdf) | 全書 36 章，從操作 shell 到撰寫 Bash 腳本。 | [PDF](https://sourceforge.net/projects/linuxcommand/files/TLCL/25.12/TLCL-25.12A.pdf/download) |
| [TLCL-25.12A-Scripts.tar.gz](TLCL-25.12A-Scripts.tar.gz) | 書中範例與練習資料。解壓後的目錄為 `TLCL-25.12-Scripts/`。 | [範例壓縮檔](https://sourceforge.net/projects/linuxcommand/files/TLCL/25.12/TLCL-25.12A-Scripts.tar.gz/download) |

## 建議閱讀順序

1. **第 1–10 章｜操作 shell。** 先練習切換目錄、操作檔案與查詢指令。第 6、7 章要留意管線、重新導向和引號如何影響指令收到的參數。第 9、10 章接著看權限與程序。
2. **第 11–13 章｜設定工作環境。** 先弄清楚 shell 從哪裡取得 `PATH`，再看編輯器與提示字元。日後遇到編譯器版本不符，可先確認 shell 實際找到哪一個執行檔。
3. **第 14–23 章｜處理日常工作。** 開始讀嵌入式 Linux 教材前，優先看第 17–20、23 章，練習找檔案、解壓原始碼、篩選建置紀錄與編譯程式。套件管理可對照 [Debian 參考手冊](../Debian_Reference/README.md)第 2 章。
4. **第 24–30 章｜完成第一支腳本。** 從 `sys_info_page` 看一支腳本如何組織輸出，再對照 `test-integer`、`read-menu` 和 `while-count`，理解條件判斷、輸入與迴圈。
5. **第 31–36 章｜處理參數與多筆資料。** 先看 `case-menu` 如何分派選項，再看 `posit-param` 和 `array-sort` 如何處理命令列參數與陣列。

[回教材總目錄](../README.md)
