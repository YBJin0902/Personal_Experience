# LKMPG｜Linux 核心模組程式設計指南

從載入第一個模組開始，逐步理解應用程式如何透過驅動程式存取硬體。

## 出處

《The Linux Kernel Module Programming Guide》由 Peter Jay Salzman、Michael Burian、Ori Pomerantz、Bob Mottram 和 Jim Huang 等人撰寫與維護。[線上版與目錄](https://sysprog21.github.io/lkmpg/) · [sysprog21 原始碼庫](https://github.com/sysprog21/lkmpg)

| 本機教材 | 內容 | 官方下載 |
| --- | --- | --- |
| [lkmpg.pdf](lkmpg.pdf) | 全書 196 頁，含程式碼與解說。 | [最新版 PDF](https://github.com/sysprog21/lkmpg/releases/download/latest/lkmpg.pdf) |
| [lkmpg-master.zip](lkmpg-master.zip) | 專案原始碼。解壓縮後，範例和 Makefile 在 `lkmpg-master/examples/`。 | [master 分支 ZIP](https://codeload.github.com/sysprog21/lkmpg/zip/refs/heads/master) |

## 建議閱讀順序

1. **第 1–4 章：載入第一個模組。** 先讀 QEMU 環境與核心標頭檔，再從 `hello-1.c` 讀到 `hello-5.c`。比較模組初始化、卸載與參數傳入的寫法。
2. **第 5、6、10 章：從應用程式追到驅動。** 對照 `chardev.c` 和 `chardev.h`，從應用程式的 `open()`、`read()`、`write()` 找到對應的 `file_operations` 回呼函式。
3. **第 7–9 章：觀察模組狀態。** 比較 procfs、sysfs 和 debugfs。讀 `hello-sysfs.c` 與 `hello-debugfs.c` 時，注意哪些資訊提供給一般程式，哪些只在除錯時需要。
4. **第 12、13、15–17 章：處理等待與資料傳遞。** 先看程序如何等待事件，再比較 mutex、spinlock 和延後執行的使用時機。回到字元裝置範例，檢查驅動如何在核心與使用者空間之間傳遞資料。
5. **第 18–21、23、29–30 章：連接硬體。** 先讀記憶體映射 I/O（MMIO）、GPIO 和中斷，再用 `devicetree.c` 對照裝置樹與驅動的配對方式。需要傳送大量資料時，回讀第 19 章的 DMA 與 `mmap`。

可搭配 [Bootlin 核心與裝置驅動實驗](../Bootlin/linux-kernel/README.md)，將書中的模組範例與開發板上的操作對照。

[回教材總目錄](../README.md)
