# Linux 核心與裝置驅動

從核心模組讀到驅動程式如何與硬體及使用者空間互動。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/linux-kernel/) · [linux-kernel-slides.pdf](linux-kernel-slides.pdf)

## 建議閱讀順序

1. 先讀核心組態、編譯與模組載入，找出模組初始化和卸載時各自執行的程式。
2. 再看裝置樹（Device Tree）和驅動模型，追蹤核心如何讓裝置與驅動配對並呼叫 probe()。
3. 接著讀裝置存取、中斷與同步，畫出應用程式發出要求、驅動處理、硬體回報完成的路徑。

## 實驗教材

依平台選一組手冊與實驗檔即可。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| BeagleBone Black | [linux-kernel-bbb-labs.pdf](linux-kernel-bbb-labs.pdf) | [linux-kernel-bbb-labs.tar.xz](linux-kernel-bbb-labs.tar.xz) |
| BeaglePlay | [linux-kernel-beagleplay-labs.pdf](linux-kernel-beagleplay-labs.pdf) | [linux-kernel-beagleplay-labs.tar.xz](linux-kernel-beagleplay-labs.tar.xz) |
| FRDM-IMX93 | [linux-kernel-imx93-frdm-labs.pdf](linux-kernel-imx93-frdm-labs.pdf) | [linux-kernel-imx93-frdm-labs.tar.xz](linux-kernel-imx93-frdm-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
