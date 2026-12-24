# Linux 開機時間最佳化

量出各啟動階段的耗時，再決定優先改善哪一段。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/boot-time/) · [boot-time-slides.pdf](boot-time-slides.pdf)

## 建議閱讀順序

1. 先定義開機的起點與終點，例如從上電到應用程式第一次提供服務。
2. 依序讀 bootloader、核心初始化、使用者空間啟動，為各階段找出可量測的時間點。
3. 選擇耗時最長的階段做實驗，再用相同起訖點比較改善幅度。

## 實驗教材

先讀手冊的實驗環境說明，再準備配套檔。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| BeagleBone Black | [boot-time-bbb-labs.pdf](boot-time-bbb-labs.pdf) | [boot-time-bbb-labs.tar.xz](boot-time-bbb-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
