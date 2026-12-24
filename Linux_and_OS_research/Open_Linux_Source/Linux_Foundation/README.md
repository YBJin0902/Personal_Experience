# Linux Foundation 技術講義

## 出處

這 42 份 PDF 選自 [Linux Foundation｜LF Live: Mentorship Series](https://events.linuxfoundation.org/lf-live-mentorship-series/)。各主題依主題列出本機講義及對應的官方投影片。若想找錄影，可用英文講題到系列頁查詢「View Recording」。

## 建議閱讀順序

初次接觸核心開發可先讀第 1、2 組，再選第 3、4 組學習追蹤與測試。第 5 至 8 組可依工作需要獨立選讀。同一主題內，建議按 README 的順序閱讀，檔名前的年份僅供辨識。

1. [嵌入式 Linux 系統](embedded-linux/README.md)｜先建立系統全貌，再看建置與除錯。若只想分析開機速度，可從第 3 份開始。
2. [Linux 核心開發與貢獻](kernel-development/README.md)｜第一次準備送出修補程式，先讀第 1 至 5 份。遇到錯誤可直接查第 6 至 8 份，最後兩份是不中斷服務更新核心的專題。
3. [核心追蹤與效能分析](tracing-and-performance/README.md)｜先讀前 3 份學會觀察核心事件，再依問題選工具。第 4、5 份聚焦 eBPF，第 6、7 份聚焦負載與資源限制。
4. [Linux 核心測試與靜態分析](kernel-testing/README.md)｜先比較兩種測試的執行位置，再讀靜態分析工具，最後看如何將測試擴展到多個平台。
5. [音效與影像驅動程式](drivers/README.md)｜音效和影像可以分開選讀。想研究影像解碼器時，先讀第 2 份了解測試環境，再讀第 3 份的實例。
6. [記憶體管理與並行存取](memory-and-concurrency/README.md)｜第 1 至 4 份聚焦記憶體的配置、追蹤和除錯。第 5、6 份接著處理多個執行緒同時存取資料的問題。
7. [排程與即時性](scheduling-and-real-time/README.md)｜先弄清計時器到期和工作實際執行之間的差異，再讀延遲分析與自訂排程。
8. [用 Rust 開發 Linux 核心模組](rust-for-linux/README.md)｜建議先熟悉核心模組的載入與卸載。這組講義來自 2021–2022 年，閱讀範例時要對照所用核心版本的 Rust API。

[回教材總目錄](../README.md)
