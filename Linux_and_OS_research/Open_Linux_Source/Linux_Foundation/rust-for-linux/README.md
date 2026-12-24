# 用 Rust 開發 Linux 核心模組

## 出處

[Linux Foundation｜LF Live: Mentorship Series](https://events.linuxfoundation.org/lf-live-mentorship-series/)。點選中文標題可開啟本機 PDF，英文講題可下載官方原檔。

## 建議閱讀順序

建議先熟悉核心模組的載入與卸載。這組講義來自 2021–2022 年，閱讀範例時要對照所用核心版本的 Rust API。

1. **[建立開發環境](2022-kernel-module-development-environment.pdf)**　先分清楚要準備的 Rust 工具鏈、核心原始碼和建置設定。

   官方原檔：[Setting Up an Environment for Writing Linux Kernel Modules In Rust](https://events.linuxfoundation.org/wp-content/uploads/2022/10/Wedson-Almeida-Filho-9_29_22-webinar-slide-deck-LF-Session-2.pdf)

2. **[撰寫核心模組](2022-writing-kernel-modules.pdf)**　從最小模組找出初始化、資源持有與卸載的對應關係。

   官方原檔：[Writing Linux Kernel Modules In Rust](https://events.linuxfoundation.org/wp-content/uploads/2022/10/Wedson-Almeida-Filho-LF-Writing-Linux-Kernel-Modules-in-Rust.pdf)

3. **[安全抽象與驅動程式](2021-safe-abstractions-and-drivers.pdf)**　看驅動程式如何將硬體操作封裝成有明確使用條件的 Rust 介面。

   官方原檔：[Rust for Linux: Writing Safe Abstractions & Drivers](https://events.linuxfoundation.org/wp-content/uploads/2021/11/2021-11-11-Linux-Foundation-LF-Live_-Mentorship-Series-Rust-for-Linux_-Writing-Safe-Abstractions-Drivers.pdf)

4. **[文件與測試](2022-documentation-and-tests.pdf)**　用範例說明介面的正確用法，再用測試驗證預期行為。

   官方原檔：[Rust for Linux: Code Documentation & Tests](https://events.linuxfoundation.org/wp-content/uploads/2022/04/2022-04-20-Linux-Foundation-LF-Live-Mentorship-Series-Rust-for-Linux-Code-Documentation-Tests.pdf)

[回 Linux Foundation 主題目錄](../README.md)
