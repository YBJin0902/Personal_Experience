# Linux 核心開發與貢獻

## 出處

[Linux Foundation｜LF Live: Mentorship Series](https://events.linuxfoundation.org/lf-live-mentorship-series/)。點選中文標題可開啟本機 PDF，英文講題可下載官方原檔。

## 建議閱讀順序

第一次準備送出修補程式，先讀第 1 至 5 份。遇到錯誤可直接查第 6 至 8 份，最後兩份是不中斷服務更新核心的專題。

1. **[核心開發模式與信任關係](2022-linux-kernel-development-model.pdf)**　認識維護者如何審查變更，以及修補程式進入上游的流程。

   官方原檔：[Trust and the Linux Kernel Development Model](https://events.linuxfoundation.org/wp-content/uploads/2022/10/GregKH-linux-trust.pdf)

2. **[用 Clang 與 LLVM 編譯核心](2024-building-linux-with-clang-and-llvm.pdf)**　了解工具鏈的選擇如何影響核心建置。

   官方原檔：[Using Clang and LLVM to Build the Linux Kernel](https://events.linuxfoundation.org/wp-content/uploads/2024/11/Nathan-Chancellor-Mentorship-Webinar-11-13-24.pdf)

3. **[用 virtme-ng 縮短測試時間](2024-virtme-ng.pdf)**　把編譯後的核心放進虛擬機，練習修改、開機與驗證。

   官方原檔：[Speeding Up Kernel Development With virtme-ng](https://events.linuxfoundation.org/wp-content/uploads/2024/10/virtme-ng.pdf)

4. **[撰寫提交說明](2020-writing-change-logs.pdf)**　練習交代原本的行為、問題原因和修改理由。

   官方原檔：[Writing Change Logs That Make Sense](https://events.linuxfoundation.org/wp-content/uploads/2020/11/Mentorship-Session_-Writing-Change-Logs-That-Make-Sense.pdf)

5. **[提高修補程式獲採納的機會](2020-getting-patches-accepted.pdf)**　檢查修改範圍、送審對象及如何回覆審查意見。

   官方原檔：[Best Practices to Getting Your Patches Accepted](https://events.linuxfoundation.org/wp-content/uploads/2020/12/maintainer-1.pdf)

6. **[回報核心錯誤](2022-reporting-kernel-bugs.pdf)**　整理核心版本、重現步驟與診斷紀錄。

   官方原檔：[Make Linux Developers Fix Your Kernel Bug](https://events.linuxfoundation.org/wp-content/uploads/2022/12/Thorsten-Leemhuis-Mentorship-12-7-22.pdf)

7. **[處理核心回歸問題](2023-handling-kernel-regressions.pdf)**　比較正常與異常的核心版本，縮小導致既有功能失效的變更範圍。

   官方原檔：[How to Report and Handle Linux Kernel Regressions](https://events.linuxfoundation.org/wp-content/uploads/2023/03/202303-lfmentor-regressions.pdf)

8. **[核心安全問題處理流程](2023-kernel-security-process.pdf)**　了解核心社群處理安全問題的通報管道與分工。

   官方原檔：[Demystifying the Linux Kernel Security Process](https://events.linuxfoundation.org/wp-content/uploads/2023/10/security-stuff.pdf)

9. **[Livepatch 入門](2024-livepatch-introduction.pdf)**　先理解執行中的核心如何切換到修補後的函式。

   官方原檔：[Kernel Livepatching: An Introduction](https://events.linuxfoundation.org/wp-content/uploads/2024/05/Linux-Livepatch_-Introduction-Mentorship-Webinar-5-22-24.pdf)

10. **[Livepatch 實作](2024-livepatch-hands-on.pdf)**　對照前一份講義，追蹤修補程式從準備到套用的過程。

   官方原檔：[Kernel Livepatching: Hands On](https://events.linuxfoundation.org/wp-content/uploads/2024/09/Linux-Livepatch_-Hands-On-Marcos-Joe-Mentorship.pdf)

[回 Linux Foundation 主題目錄](../README.md)
