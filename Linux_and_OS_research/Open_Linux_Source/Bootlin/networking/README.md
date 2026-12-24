# 嵌入式 Linux 網路

沿著封包的收發路徑理解網路設定與核心處理。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/networking/) · [networking-slides.pdf](networking-slides.pdf)

## 建議閱讀順序

1. 先看乙太網路、IP 位址與路由，辨認主機、網路介面和目標板之間的關係。
2. 再看封包從網路控制器經驅動程式進入核心網路堆疊的過程。
3. 回到實驗拓樸，依序檢查實體連線、介面設定和封包流向，判斷連線中斷在哪一層。

## 實驗教材

先讀手冊的實驗環境說明，再準備配套檔。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| ESPRESSObin | [networking-espressobin-labs.pdf](networking-espressobin-labs.pdf) | [networking-espressobin-labs.tar.xz](networking-espressobin-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
