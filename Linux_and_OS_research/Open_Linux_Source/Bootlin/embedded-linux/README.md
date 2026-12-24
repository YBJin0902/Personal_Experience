# 嵌入式 Linux 系統開發

從開機流程看懂應用程式如何啟動。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/embedded-linux/) · [embedded-linux-slides.pdf](embedded-linux-slides.pdf)

## 建議閱讀順序

1. 先看系統架構與交叉編譯，分清楚哪些工具在開發主機執行、哪些檔案要放到目標板。
2. 接著沿著開機流程讀 bootloader、Linux 核心與根檔案系統，記下每個階段載入的檔案。
3. 最後看應用程式部署與 Buildroot，對照手動建立的最小系統，找出哪些步驟可以自動化。

## 實驗教材

依平台選一組手冊與實驗檔即可。若手邊沒有開發板，可先用 QEMU 模擬器。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| QEMU 模擬器 | [embedded-linux-qemu-labs.pdf](embedded-linux-qemu-labs.pdf) | [embedded-linux-qemu-labs.tar.xz](embedded-linux-qemu-labs.tar.xz) |
| BeagleBone Black | [embedded-linux-bbb-labs.pdf](embedded-linux-bbb-labs.pdf) | [embedded-linux-bbb-labs.tar.xz](embedded-linux-bbb-labs.tar.xz) |
| BeaglePlay | [embedded-linux-beagleplay-labs.pdf](embedded-linux-beagleplay-labs.pdf) | [embedded-linux-beagleplay-labs.tar.xz](embedded-linux-beagleplay-labs.tar.xz) |
| FRDM-IMX93 | [embedded-linux-imx93-frdm-labs.pdf](embedded-linux-imx93-frdm-labs.pdf) | [embedded-linux-imx93-frdm-labs.tar.xz](embedded-linux-imx93-frdm-labs.tar.xz) |
| STM32MP1 | [embedded-linux-stm32mp1-labs.pdf](embedded-linux-stm32mp1-labs.pdf) | [embedded-linux-stm32mp1-labs.tar.xz](embedded-linux-stm32mp1-labs.tar.xz) |
| STM32MP2 | [embedded-linux-stm32mp2-labs.pdf](embedded-linux-stm32mp2-labs.pdf) | [embedded-linux-stm32mp2-labs.tar.xz](embedded-linux-stm32mp2-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
