# Linux From Scratch｜從原始碼建立 Linux 系統

讀過 [Bootlin 嵌入式 Linux 系統開發](../Bootlin/embedded-linux/README.md)或完成一次 [Buildroot 建置](../Buildroot/README.md) 後，再用這本書追蹤編譯器、函式庫、基本工具和核心如何組成能獨立開機的系統。

## 出處

本機收錄 Linux From Scratch（LFS）官方 **13.1-systemd** 英文版，出版日期為 2026 年 9 月 1 日，共 344 頁。

[開啟本機 PDF](LFS-SYSD-BOOK-13.1.pdf) · [官方下載目錄](https://www.linuxfromscratch.org/lfs/downloads/stable-systemd/) · [官方 PDF](https://www.linuxfromscratch.org/lfs/downloads/stable-systemd/LFS-SYSD-BOOK-13.1.pdf) · [13.1 線上目錄](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/)

## 建議閱讀順序

第 5–8 章的工具會用來建置後續套件。跟著手冊操作時，請依本版章節順序使用書中指定的套件與補丁。

| 順序 | 章節 | 閱讀時要釐清的問題 |
| --- | --- | --- |
| 1 | 第 1–2 章 | 建置主機已經有哪些工具？新系統要放在哪裡？先分清楚主機的根目錄和 `$LFS` 指向的建置目錄。 |
| 2 | 第 3–4 章 | 哪些原始碼和補丁要先備妥？為什麼要建立專用的 lfs 使用者，並控制 PATH 的搜尋順序？ |
| 3 | 第 5–6 章 | 先追蹤 Binutils、GCC、Linux API 標頭檔與 glibc 的建置順序，再看新的工具鏈如何編出暫用的 shell 和基本指令。 |
| 4 | 第 7 章 | 進入 chroot 前後，根目錄和可用工具有什麼變化？回頭找出哪些暫用工具讓新環境能繼續建置。 |
| 5 | 第 8 章 | 對照前面的暫用工具，了解為什麼要在新環境內重新建置正式的工具鏈、函式庫和系統程式。 |
| 6 | 第 9–11 章 | 先看 systemd 與網路設定，再讀檔案系統掛載表、核心編譯與 GRUB。最後追蹤第一次重新開機時，核心如何找到根檔案系統並啟動服務。 |

若想知道這些步驟如何自動化，可回讀 [Buildroot 手冊](../Buildroot/README.md)第 6、9、18 章，對照工具鏈、根檔案系統設定與套件建置規則。

[回教材總目錄](../README.md)
