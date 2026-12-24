# Linux 教材閱讀指南

## 出處

| 本機教材 | 官方來源 | 收錄內容 |
| --- | --- | --- |
| [Bootlin](Bootlin/README.md) | [Bootlin 官方教材庫](https://bootlin.com/docs/) | 11 門課程的投影片，以及 21 組實驗手冊與配套檔。 |
| [Linux Foundation](Linux_Foundation/README.md) | [Linux Foundation｜LF Live: Mentorship Series](https://events.linuxfoundation.org/lf-live-mentorship-series/) | 8 個主題、42 份公開技術講義。 |
| [LKMPG](LKMPG/README.md) | [核心模組程式設計指南](https://sysprog21.github.io/lkmpg/) · [範例原始碼](https://github.com/sysprog21/lkmpg) | 196 頁的核心模組指南與範例程式 ZIP。 |
| [Buildroot](Buildroot/README.md) | [Buildroot 官方文件](https://buildroot.org/docs.html) | 149 頁的穩定版使用手冊，涵蓋映像檔建置、專案設定與新增套件。 |
| [OSTEP](OSTEP/README.md) | [Operating Systems: Three Easy Pieces 作者網站](https://pages.cs.wisc.edu/~remzi/OSTEP/) | 第 1–57 章、書前資料與附錄，共 68 份 PDF，附中文章節索引。 |
| [The Linux Command Line](The_Linux_Command_Line/README.md) | [William Shotts 的書籍頁](https://linuxcommand.org/tlcl.php) | 網路第 7 版（25.12A），含 36 章英文教材與範例腳本壓縮檔。 |
| [Debian 參考手冊](Debian_Reference/README.md) | [Debian 繁體中文文件](https://www.debian.org/doc/manuals/debian-reference/index.zh-tw.html) | 繁中第 2.156 版，涵蓋套件管理、服務啟動、權限與網路設定。 |
| [Yocto Project](Yocto/README.md) | [Yocto 官方文件 6.1.1](https://docs.yoctoproject.org/6.1.1/downloads.html) | 英文合訂版，共 2,226 頁，包含快速建置、配方、映像檔與開發板支援。 |
| [Linux From Scratch](Linux_From_Scratch/README.md) | [LFS 官方下載目錄](https://www.linuxfromscratch.org/lfs/downloads/stable-systemd/) | 13.1-systemd 英文版，共 344 頁，從原始碼建立工具鏈、根檔案系統與可開機的 Linux 系統。 |

## 建議閱讀順序

以「能啟動自己的 Linux 系統，再為它加入一個裝置驅動」為主線。

1. **熟悉命令列與建置主機。** 先讀 [The Linux Command Line](The_Linux_Command_Line/README.md) 第 1–10 章，練習檔案操作、管線、權限與程序管理。若使用 Debian，再讀 [《Debian 參考手冊》](Debian_Reference/README.md)第 2、3、5 章，練習查套件、服務和網路狀態。
2. **理解程序與記憶體。** 選讀 [OSTEP](OSTEP/README.md) 第 2、4–7 章，了解程序如何建立與取得 CPU，再讀第 13–15、18–19 章，理解虛擬位址如何對應到實體記憶體。
3. **看懂開機過程。** 先讀 [Linux Foundation 嵌入式 Linux 概覽](Linux_Foundation/embedded-linux/README.md)的第 1 份講義，再跟著 [Bootlin 系統開發](Bootlin/embedded-linux/README.md)做出可以開機的最小系統。手邊沒有開發板可選 QEMU。
4. **建置自己的系統映像檔。** 依專案選一條路，先讓映像檔成功開機，再把自己的程式加進去。
   - **Buildroot**：跟著 [Bootlin 的 Buildroot 實驗](Bootlin/buildroot/README.md)完成第一次建置，搭配 [Buildroot 官方手冊](Buildroot/README.md)第 1–4、6–8 章查設定，再讀第 9、18 章加入自訂套件。
   - **Yocto**：先讀 [Yocto 官方手冊](Yocto/README.md)的 Quick Build，用 QEMU 驗證映像檔。搭配 [Bootlin 的 Yocto 課程](Bootlin/yocto/README.md)，按 Development Tasks Manual 第 3、5、4 章的順序，建立 layer、撰寫 recipe，再把套件放進映像檔。
5. **選讀：手動建立 Linux 系統。** 若想知道建置工具代勞了哪些步驟，讀 [Linux From Scratch](Linux_From_Scratch/README.md) 第 2–4 章準備環境，第 5–8 章建立工具鏈與基本系統，最後讀第 9–11 章完成設定與開機。想先寫驅動程式可直接跳到第 6 步。
6. **從應用程式追到裝置。** 先讀 [OSTEP](OSTEP/README.md) 第 26–32、36 章，理解執行緒同步與裝置 I/O。接著讀 [LKMPG](LKMPG/README.md) 第 1–6、10 章，從載入第一個模組開始，追蹤應用程式的 `read()` 如何呼叫字元裝置驅動。
7. **讓驅動程式與硬體配對。** 搭配 [Bootlin 核心與裝置驅動實驗](Bootlin/linux-kernel/README.md)，選讀 [LKMPG](LKMPG/README.md) 第 18–21、23、29–30 章，練習裝置樹配對、暫存器存取與中斷處理。再從 [Linux Foundation 驅動程式案例](Linux_Foundation/drivers/README.md)選一個子系統研讀。
8. **定位問題並驗證修改。** 從 [嵌入式除錯](Bootlin/debugging/README.md)開始，用 [核心追蹤與效能分析](Linux_Foundation/tracing-and-performance/README.md)還原事件順序，最後讀 [核心測試](Linux_Foundation/kernel-testing/README.md)，確認問題能穩定重現並驗證修正。

## 依目標接續閱讀

| 想解決的問題 | 建議順序 |
| --- | --- |
| 開機太慢 | [拆解各階段耗時](Bootlin/boot-time/README.md) → [第 4 份講義：開機追蹤](Linux_Foundation/embedded-linux/README.md) |
| 即時工作偶爾延遲 | [PREEMPT_RT](Bootlin/preempt-rt/README.md) → [計時器與排程延遲](Linux_Foundation/scheduling-and-real-time/README.md) |
| 多核心下出現不穩定的錯誤 | [記憶體與並行存取](Linux_Foundation/memory-and-concurrency/README.md) → [測試與靜態分析](Linux_Foundation/kernel-testing/README.md) |
| 準備貢獻核心程式碼 | [核心開發與送審](Linux_Foundation/kernel-development/README.md) → [核心測試](Linux_Foundation/kernel-testing/README.md) |
