# Yocto Project｜嵌入式 Linux 映像檔建置

第一次讀這份手冊，先找出一個應用程式如何從原始碼變成開發板上的套件。手冊收錄多本文件，建議用 PDF 書籤或搜尋下表中的英文標題跳轉。

## 出處

本機收錄 Yocto Project **6.1.1** 英文合訂版，共 2,226 頁。章號以各分冊的目錄為準。可在[官方版本資訊](https://www.yoctoproject.org/development/releases/)查詢各版本的維護狀態。

[開啟本機 PDF](theyoctoproject.pdf) · [官方下載頁](https://docs.yoctoproject.org/6.1.1/downloads.html) · [官方原檔](https://docs.yoctoproject.org/6.1.1/_static/theyoctoproject.pdf) · [線上目錄](https://docs.yoctoproject.org/6.1.1/index.html)

## 建議閱讀順序

| 順序 | 分冊或章節 | 閱讀重點 |
| --- | --- | --- |
| 1 | Yocto Project Quick Build | 先看建置主機的需求，再按範例建置 `core-image-sato`，用 QEMU 開機。記下目標機器、映像檔名稱與輸出位置。 |
| 2 | Overview and Concepts Manual | 沿著一個套件的建置過程，理解 BitBake 如何讀取配方（recipe）、執行任務（task），再將套件納入映像檔（image）。 |
| 3 | Development Tasks Manual 第 3 章 | 建立自己的 layer，確認 BitBake 能找到它。把開發板設定與自己新增的應用程式分開管理。 |
| 4 | Development Tasks Manual 第 5 章 → 第 4 章 | 先寫一份配方，讓程式能編譯並產生套件，再修改映像檔的套件清單。重新開機後，確認程式能在目標系統上執行。 |
| 5 | Board Support Package (BSP) Manual → Linux Kernel Development Manual | 從 QEMU 換到實體板時，先找出板子的 MACHINE 設定，再看核心設定、補丁與裝置樹放在哪個 layer。 |

## 搭配實驗

可從 [Bootlin Yocto 課程](../Bootlin/yocto/README.md)選一套符合開發板的實驗。操作時沿用實驗手冊指定的版本，查詢 6.1.1 的變數和設定時再翻到這份合訂本的 **Reference Manual**。

[回教材總目錄](../README.md)
