# 記憶體管理與並行存取

## 出處

[Linux Foundation｜LF Live: Mentorship Series](https://events.linuxfoundation.org/lf-live-mentorship-series/)。點選中文標題可開啟本機 PDF，英文講題可下載官方原檔。

## 建議閱讀順序

第 1 至 4 份聚焦記憶體的配置、追蹤和除錯。第 5、6 份接著處理多個執行緒同時存取資料的問題。

1. **[Huge Pages 大型記憶體頁面](2022-huge-pages.pdf)**　從頁面大小理解頁表開銷與位址轉換成本。

   官方原檔：[Huge Page Concepts in Linux](https://events.linuxfoundation.org/wp-content/uploads/2022/03/Huge-Page-Concepts.pdf)

2. **[Maple Tree 資料結構](2024-maple-tree.pdf)**　看核心如何表示、查找與更新一段連續的位址範圍。

   官方原檔：[The Maple Tree: Structure and Algorithms](https://events.linuxfoundation.org/wp-content/uploads/2024/10/LF-Maple-Tree-Presentation-Liam-Howlett-Mentorship-Webinar-11-9-24.pdf)

3. **[Memoptimizer](2021-memoptimizer.pdf)**　了解如何觀察系統記憶體用量與壓力變化。

   官方原檔：[Memoptimizer Watches Your Memory Usage So You Don’t Have To!](https://events.linuxfoundation.org/wp-content/uploads/2021/10/LF_Live_memoptimizer.pdf)

4. **[記憶體管理除錯](2023-debugging-memory-management.pdf)**　從系統異常現象回推需要檢查的記憶體管理資訊。

   官方原檔：[Debugging Linux Memory Management Subsystem](https://events.linuxfoundation.org/wp-content/uploads/2023/06/LF_Live_mm_debug-Khalid-Aziz.pdf)

5. **[RCU 進階案例](2022-rcu-usage-additional-examples.pdf)**　追蹤讀者、更新者與舊物件的生命週期，判斷何時能回收記憶體。

   官方原檔：[Unraveling RCU-Usage Mysteries (Additional Use Cases)](https://events.linuxfoundation.org/wp-content/uploads/2022/02/RCUusageAdditional.2022.02.22b.LF-1.pdf)

6. **[Kernel Concurrency Sanitizer（KCSAN）](2023-kernel-concurrency-sanitizer.pdf)**　練習判讀資料競爭報告，找出同時存取共用資料的位置。

   官方原檔：[The Kernel Concurrency Sanitizer](https://events.linuxfoundation.org/wp-content/uploads/2023/07/Marco-Elver-LF-Mentorship-Series-The-Kernel-Concurrency-Sanitizer.pdf)

[回 Linux Foundation 主題目錄](../README.md)
