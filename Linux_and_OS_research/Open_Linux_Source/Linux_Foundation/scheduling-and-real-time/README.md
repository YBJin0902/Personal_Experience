# 排程與即時性

## 出處

[Linux Foundation｜LF Live: Mentorship Series](https://events.linuxfoundation.org/lf-live-mentorship-series/)。點選中文標題可開啟本機 PDF，英文講題可下載官方原檔。

## 建議閱讀順序

先弄清計時器到期和工作實際執行之間的差異，再讀延遲分析與自訂排程。

1. **[計時器、時間維護與無週期性時鐘中斷（tickless）模式](2024-timers-timekeeping-and-tickless-kernels.pdf)**　認識時鐘來源、計時器事件，以及核心何時能停止週期性 tick。

   官方原檔：[The Ticking Beast: a Deep Dive Into Timers, Timekeeping, Tick and Tickless Kernels](https://events.linuxfoundation.org/wp-content/uploads/2024/02/Joel-Fernandes-Mentorship-Webinar-The-Ticking-Beast-LF-webinar-Feb-22nd-2024-public-copy.pdf)

2. **[用 rtla timerlat 分析延遲](2024-rtla-timerlat-debugging.pdf)**　區分計時器中斷的延遲和執行緒被排程的延遲，定位尖峰來源。

   官方原檔：[rtla timerlat: Debugging Real-Time Linux Scheduling Latency](https://events.linuxfoundation.org/wp-content/uploads/2024/04/Daniel-Bristot-de-Oliveira-Mentorship-Webinar-4-3-24-Timerlat-2024.pdf)

3. **[用 sched_ext 設計排程器](2025-custom-linux-schedulers-sched-ext.pdf)**　觀察排程策略如何決定下一個可執行的工作，並比較不同策略的目標。

   官方原檔：[Designing Custom Linux Schedulers with sched_ext](https://events.linuxfoundation.org/wp-content/uploads/2025/01/Andrea-Righi-Mentorship-1_22_25-scx.pdf)

[回 Linux Foundation 主題目錄](../README.md)
