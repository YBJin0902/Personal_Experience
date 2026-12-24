# PREEMPT_RT 即時 Linux

找出即時工作被喚醒後，為何還要等待才能執行。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/preempt-rt/) · [preempt-rt-slides.pdf](preempt-rt-slides.pdf)

## 建議閱讀順序

1. 先讀排程策略與優先權，分辨週期、截止時間與喚醒延遲。
2. 再看 PREEMPT_RT 對鎖與中斷處理的影響，理解哪些區段可能延後高優先權工作。
3. 最後看延遲量測，在不同負載下比較最大延遲，並追查異常尖峰。

## 實驗教材

先讀手冊的實驗環境說明，再準備配套檔。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| STM32MP1 | [preempt-rt-stm32mp1-labs.pdf](preempt-rt-stm32mp1-labs.pdf) | [preempt-rt-stm32mp1-labs.tar.xz](preempt-rt-stm32mp1-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
