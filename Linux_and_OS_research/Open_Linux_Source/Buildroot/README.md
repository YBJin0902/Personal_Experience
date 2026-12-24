# Buildroot 官方使用手冊

以「從預設設定建立映像檔，再把自己的程式放進系統」為閱讀目標。

## 出處

[Buildroot 官方文件頁](https://buildroot.org/docs.html)提供穩定版（Stable）和開發版（Nightly）。這裡收錄官方穩定版《The Buildroot user manual》，共 149 頁。

[開啟本機手冊](manual.pdf) · [官方穩定版 PDF](https://buildroot.org/downloads/manual/manual.pdf) · [線上章節目錄](https://buildroot.org/downloads/manual/manual.html)

## 建議閱讀順序

| 順序 | 手冊章節 | 閱讀重點 |
| --- | --- | --- |
| 1 | 第 1–4 章 | 確認 Linux 建置主機需要哪些工具。從現成的開發板設定開始，讀懂第一次建置的流程。 |
| 2 | 第 6–8 章 | 找出交叉編譯工具鏈、核心、套件及根檔案系統的設定位置。先分清楚哪些工具在主機執行、哪些程式會放進目標板。 |
| 3 | 第 14.1 節、第 11 章 | 看如何啟動產生的映像檔。若開機停在某一階段，回到第 11 章比對症狀。 |
| 4 | 第 9 章 | 先保存自己的 defconfig，再用 rootfs overlay 加入設定檔。需要把專案設定放在 Buildroot 原始碼樹之外時，讀第 9.2 節的 br2-external。 |
| 5 | 第 15、18 章 | 先理解建置流程，再看套件的 Config.in 和 .mk 如何分別處理選單與建置規則。若要整合核心模組，接著讀第 18.21 節。 |
| 6 | 第 17 章 | 要支援新開發板時，對照既有板子的設定，整理硬體相關檔案和映像檔產生方式。 |

## 搭配實驗

第一次操作可先跟著 [Bootlin Buildroot 實驗手冊](../Bootlin/buildroot/README.md)完成建置。查看建置結果時，先找 `output/images/` 裡的映像檔，再比對 `output/target/` 中哪些應用程式和設定檔會進入根檔案系統。

[回教材總目錄](../README.md)
