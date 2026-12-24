# 核心追蹤與效能分析

## 出處

[Linux Foundation｜LF Live: Mentorship Series](https://events.linuxfoundation.org/lf-live-mentorship-series/)。點選中文標題可開啟本機 PDF，英文講題可下載官方原檔。

## 建議閱讀順序

先讀前 3 份學會觀察核心事件，再依問題選工具。第 4、5 份聚焦 eBPF，第 6、7 份聚焦負載與資源限制。

1. **[Linux 追蹤入門](2022-introduction-to-linux-tracing.pdf)**　區分事件、追蹤點與時間軸，先想清楚要量哪一段執行時間。

   官方原檔：[An Introduction to Linux Tracing and its Concepts](https://events.linuxfoundation.org/wp-content/uploads/2022/10/elena-zannoni-tracing-tutorial-LF-2021.pdf)

2. **[ftrace](2022-ftrace.pdf)**　沿著函式呼叫與事件紀錄，還原一次核心操作的先後順序。

   官方原檔：[Tracing with Ftrace: Critical Tooling for Linux Development](https://events.linuxfoundation.org/wp-content/uploads/2022/10/Steven-Rostedt-ftrace-mentorship-2021.pdf)

3. **[核心除錯技巧](2023-linux-kernel-debugging.pdf)**　將異常訊息、呼叫堆疊與追蹤結果放在一起判讀。

   官方原檔：[Linux Kernel Debugging Tricks of the Trade](https://events.linuxfoundation.org/wp-content/uploads/2023/09/Joels-Linux-Kernel-Debugging-Webinar-2023.pdf)

4. **[透過 eBPF 追蹤核心](2023-kernel-tracing-with-ebpf.pdf)**　了解如何在觀測點取得資料並彙整事件。

   官方原檔：[Kernel Tracing Using eBPF](https://events.linuxfoundation.org/wp-content/uploads/2023/08/Vandana-Salve-Mentorship-8-2-23-KernelTracing_eBPF.pdf)

5. **[用 Rust 檢查 eBPF 效能回歸](2023-ebpf-performance-regressions-with-rust.pdf)**　練習比較修改前後的效能，判斷程式是否變慢。

   官方原檔：[Run Fast! Catch Performance Regressions in eBPF with Rust](https://events.linuxfoundation.org/wp-content/uploads/2023/11/Everett-Pompeii-Mentorship-11-2-23-Run-Fast-Catch-Performance-Regressions-in-eBPF-with-Rust.pdf)

6. **[stress-ng 壓力測試](2022-stress-ng.pdf)**　理解如何選擇 CPU、記憶體或 I/O 負載來重現問題。

   官方原檔：[Stress-ng: How to Stress Test Your Computer (and Possibly Break It)](https://events.linuxfoundation.org/wp-content/uploads/2022/10/Colin-Ian-King-Mentorship-Stress-ng.pdf)

7. **[cgroup v2 資源控制](2022-cgroup2-resource-control.pdf)**　對照 resctl-demo，觀察多組工作競爭資源時的分配結果。

   官方原檔：[A Tour of cgroup2 Resource Control with resctl-demo](https://events.linuxfoundation.org/wp-content/uploads/2022/10/Tejun-Heo-resctl-demo-lf-mentorship.pdf)

[回 Linux Foundation 主題目錄](../README.md)
