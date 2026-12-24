# Linux 核心測試與靜態分析

## 出處

[Linux Foundation｜LF Live: Mentorship Series](https://events.linuxfoundation.org/lf-live-mentorship-series/)。點選中文標題可開啟本機 PDF，英文講題可下載官方原檔。

## 建議閱讀順序

先比較兩種測試的執行位置，再讀靜態分析工具，最後看如何將測試擴展到多個平台。

1. **[KUnit 測試策略](2021-kunit-testing-strategies.pdf)**　從核心內部函式出發，挑出可獨立驗證的行為。

   官方原檔：[KUnit Testing Strategies](https://events.linuxfoundation.org/wp-content/uploads/2021/03/KUnit-Testing-Strategies.pdf)

2. **[Kselftest](2022-kselftest.pdf)**　從使用者空間操作核心介面，觀察整體功能是否符合預期。

   官方原檔：[Kernel Validation With Kselftest](https://events.linuxfoundation.org/wp-content/uploads/2022/10/Shuah-Khan-Kernel-Validation-With-Kselftest.pdf)

3. **[Smatch 靜態分析](2022-smatch-static-analysis.pdf)**　看工具如何沿著程式路徑找出可疑的狀態與錯誤處理。

   官方原檔：[New Ideas for Smatch (Static Analysis)](https://events.linuxfoundation.org/wp-content/uploads/2022/10/Dan-Carpenter-Smatch-Mentorship-Series-Presentation-Template.pdf)

4. **[Coccinelle 教學](2021-coccinelle-tutorial.pdf)**　用語意補丁描述程式碼模式，找出多處需要一致修改的地方。

   官方原檔：[Coccinelle: Automating Large-scale Evolution and Bug Finding in C Code](https://events.linuxfoundation.org/wp-content/uploads/2021/02/coccinelle_tutorial.pdf)

5. **[KernelCI](2024-kernelci.pdf)**　理解如何整合建置、開機和跨硬體測試結果，追蹤失敗的版本。

   官方原檔：[KernelCI: Travel Guide 2024](https://events.linuxfoundation.org/wp-content/uploads/2024/03/lf-virtual-mentoring-2024-03-21-kernelci-gtucker-010.pdf)

[回 Linux Foundation 主題目錄](../README.md)
