# OSTEP｜Operating Systems: Three Easy Pieces

## 出處

本書由威斯康辛大學麥迪遜分校的 Remzi H. Arpaci-Dusseau 與 Andrea C. Arpaci-Dusseau 合著，安全性章節由 Peter Reiher 撰寫。作者網站標示版本為 1.10。[作者網站與免費章節](https://pages.cs.wisc.edu/~remzi/OSTEP/)

本機收錄作者公開的 68 份獨立 PDF，保留原始英文檔名。下方中文標題連到英文原文。書中的程式範例與作業可在 [範例程式庫](https://github.com/remzi-arpacidusseau/ostep-code)及 [作業說明](https://pages.cs.wisc.edu/~remzi/OSTEP/Homework/homework.html)查閱。

## 建議閱讀順序

先讀 [前言](preface.pdf)，再看 [原書目錄](toc.pdf)。完整閱讀可按第 1 至 57 章前進。若想搭配 Linux 驅動開發，建議先讀以下四組。

1. **程序怎麼取得 CPU？** 從 [第 2 章](intro.pdf)開始，接著讀第 4–7 章。把建立程序、執行程式、等待結束與排程串在一起。
2. **程式看到的位址代表什麼？** 先讀第 13–15 章，再讀第 18–19 章，追蹤一次記憶體存取如何從虛擬位址找到實體頁面。
3. **兩個執行緒怎麼共用資料？** 讀第 26–32 章。從同時修改計數器的例子，理解鎖、條件變數與號誌各自處理什麼問題。
4. **程式如何等到裝置完成 I/O？** 先讀 [第 36 章 I/O 裝置](file-devices.pdf)，再讀第 39–40 章。接著對照 [LKMPG 字元裝置驅動範例](../LKMPG/README.md)，把應用程式的讀寫動作對應到核心介面。

## 章節索引

### 第 1–2 章　導論

1. [開場對話](dialogue-threeeasy.pdf)
2. [作業系統導論](intro.pdf)

### 第 3–11 章　CPU 虛擬化與排程

3. [CPU 虛擬化導讀](dialogue-virtualization.pdf)
4. [程序](cpu-intro.pdf)
5. [程序 API](cpu-api.pdf)
6. [受限直接執行](cpu-mechanisms.pdf)
7. [CPU 排程](cpu-sched.pdf)
8. [多層回饋佇列（MLFQ）](cpu-sched-mlfq.pdf)
9. [彩票排程](cpu-sched-lottery.pdf)
10. [多處理器排程](cpu-sched-multi.pdf)
11. [CPU 虛擬化回顧](cpu-dialogue.pdf)

### 第 12–24 章　虛擬記憶體

12. [虛擬記憶體導讀](dialogue-vm.pdf)
13. [位址空間](vm-intro.pdf)
14. [記憶體 API](vm-api.pdf)
15. [位址轉換](vm-mechanism.pdf)
16. [分段](vm-segmentation.pdf)
17. [可用空間管理](vm-freespace.pdf)
18. [分頁入門](vm-paging.pdf)
19. [轉譯後備緩衝區（TLB）](vm-tlbs.pdf)
20. [進階頁表](vm-smalltables.pdf)
21. [記憶體交換機制](vm-beyondphys.pdf)
22. [頁面置換策略](vm-beyondphys-policy.pdf)
23. [完整的虛擬記憶體系統](vm-complete.pdf)
24. [虛擬記憶體回顧](vm-dialogue.pdf)

### 第 25–34 章　並行處理

25. [並行處理導讀](dialogue-concurrency.pdf)
26. [並行處理與執行緒](threads-intro.pdf)
27. [執行緒 API](threads-api.pdf)
28. [鎖](threads-locks.pdf)
29. [使用鎖的資料結構](threads-locks-usage.pdf)
30. [條件變數](threads-cv.pdf)
31. [號誌（Semaphore）](threads-sema.pdf)
32. [並行程式常見錯誤](threads-bugs.pdf)
33. [事件驅動的並行處理](threads-events.pdf)
34. [並行處理回顧](threads-dialogue.pdf)

### 第 35–46 章　I/O 與檔案系統

35. [持久性導讀](dialogue-persistence.pdf)
36. [I/O 裝置](file-devices.pdf)
37. [硬碟](file-disks.pdf)
38. [磁碟陣列（RAID）](file-raid.pdf)
39. [檔案與目錄](file-intro.pdf)
40. [檔案系統實作](file-implementation.pdf)
41. [快速檔案系統（FFS）](file-ffs.pdf)
42. [檔案系統檢查與日誌](file-journaling.pdf)
43. [日誌結構檔案系統（LFS）](file-lfs.pdf)
44. [快閃記憶體與固態硬碟](file-ssd.pdf)
45. [資料完整性與保護](file-integrity.pdf)
46. [持久性回顧](file-dialogue.pdf)

### 第 47–51 章　分散式系統

47. [分散式系統導讀](dialogue-distribution.pdf)
48. [分散式系統](dist-intro.pdf)
49. [網路檔案系統（NFS）](dist-nfs.pdf)
50. [Andrew 檔案系統（AFS）](dist-afs.pdf)
51. [分散式系統回顧](dist-dialogue.pdf)

### 第 52–57 章　安全性

52. [安全性導讀](dialogue-security.pdf)
53. [系統安全概論](security-intro.pdf)
54. [身分驗證](security-authentication.pdf)
55. [存取控制](security-access.pdf)
56. [密碼學概論](security-crypto.pdf)
57. [分散式系統安全](security-distributed.pdf)

## 書前資料與附錄

- [獻詞](dedication.pdf)、[前言](preface.pdf)、[原書目錄](toc.pdf)。
- 讀完第 24 章後，可接著讀 [虛擬機器對話](dialogue-vmm.pdf) 與 [虛擬機器導論](vmm-intro.pdf)。
- 讀完第 30 章後，可接著讀[監視器對話](dialogue-monitors.pdf) 與 [監視器（Monitors）](threads-monitors.pdf)。
- 實驗按 [實驗導讀](dialogue-labs.pdf) → [實驗教學](lab-tutorial.pdf) → [系統實驗](lab-projects-systems.pdf)或 [xv6 實驗](lab-projects-xv6.pdf)的順序選讀。

[回教材總目錄](../README.md)
