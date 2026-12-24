# Bootlin 嵌入式 Linux 課程

## 出處

教材來自 [Bootlin 官方教材庫](https://bootlin.com/docs/)與 [Bootlin 課程總覽](https://bootlin.com/training/)。各課程的 README 都附上官方下載目錄和本機檔案連結。

## 建議閱讀順序

先讀第 1 門，建立基本概念。第 2、3 門選一種建置系統即可。接著讀第 4、5 門，再依開發板或專案需求挑選第 6 至 11 門。

1. [嵌入式 Linux 系統開發](embedded-linux/README.md)｜從開機流程看懂應用程式如何啟動。
2. [用 Buildroot 建立系統映像檔](buildroot/README.md)｜把工具鏈、核心及應用程式整合成可重建的系統。
3. [Yocto Project 與 OpenEmbedded](yocto/README.md)｜學會用自訂的 layer 管理套件和映像檔。
4. [Linux 核心與裝置驅動](linux-kernel/README.md)｜從核心模組讀到驅動程式如何與硬體及使用者空間互動。
5. [嵌入式 Linux 除錯與效能分析](debugging/README.md)｜練習重現問題、定位原因，再量測修正效果。
6. [Linux 開機時間最佳化](boot-time/README.md)｜量出各啟動階段的耗時，再決定優先改善哪一段。
7. [PREEMPT_RT 即時 Linux](preempt-rt/README.md)｜找出即時工作被喚醒後，為何還要等待才能執行。
8. [嵌入式 Linux 網路](networking/README.md)｜沿著封包的收發路徑理解網路設定與核心處理。
9. [嵌入式 Linux 系統安全](security/README.md)｜理解從開機映像檔到使用者程式的信任關係。
10. [嵌入式 Linux 音訊](audio/README.md)｜沿著一段聲音資料理解應用程式與音訊硬體的介面。
11. [Linux 圖形與顯示系統](graphics/README.md)｜從一張畫面的產生過程，理解繪圖與顯示硬體的分工。

## 實驗檔怎麼選

以開發板型號選一列，搭配同名的 `-labs.pdf` 和 `-labs.tar.xz`。先看手冊的環境需求，再解壓縮配套檔，按實驗進度回讀投影片。只有投影片的課程可直接依主題閱讀。

[回教材總目錄](../README.md)
