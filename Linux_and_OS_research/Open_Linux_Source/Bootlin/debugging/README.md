# 嵌入式 Linux 除錯與效能分析

練習重現問題、定位原因，再量測修正效果。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/debugging/) · [debugging-slides.pdf](debugging-slides.pdf)

## 建議閱讀順序

1. 先讀除錯環境與符號資訊，釐清問題出在應用程式、函式庫或核心。
2. 從使用者空間的系統呼叫與除錯器開始，再看核心事件追蹤，找出程式在哪個位置等待。
3. 最後讀效能分析，在相同負載下比較修改前後的執行時間與熱點。

## 實驗教材

依平台選一組手冊與實驗檔即可。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| BeaglePlay | [debugging-beagleplay-labs.pdf](debugging-beagleplay-labs.pdf) | [debugging-beagleplay-labs.tar.xz](debugging-beagleplay-labs.tar.xz) |
| STM32MP1 | [debugging-stm32mp1-labs.pdf](debugging-stm32mp1-labs.pdf) | [debugging-stm32mp1-labs.tar.xz](debugging-stm32mp1-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
