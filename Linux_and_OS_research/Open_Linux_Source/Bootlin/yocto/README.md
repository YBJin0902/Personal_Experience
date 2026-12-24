# Yocto Project 與 OpenEmbedded

學會用自訂的 layer 管理套件和映像檔。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/yocto/) · [yocto-slides.pdf](yocto-slides.pdf)

## 建議閱讀順序

1. 先看第一次建置流程，分辨 BitBake、recipe、layer 和 image 各自負責什麼。
2. 挑一個套件，沿著取得原始碼、編譯、安裝與封裝的順序讀 recipe。
3. 再看如何用自己的 layer 修改配方，將套件納入映像檔，並區分硬體與發行版設定。

## 實驗教材

依平台選一組手冊與實驗檔即可。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| BeagleBone Black | [yocto-bbb-labs.pdf](yocto-bbb-labs.pdf) | [yocto-bbb-labs.tar.xz](yocto-bbb-labs.tar.xz) |
| BeaglePlay | [yocto-beagleplay-labs.pdf](yocto-beagleplay-labs.pdf) | [yocto-beagleplay-labs.tar.xz](yocto-beagleplay-labs.tar.xz) |
| FRDM-IMX93 | [yocto-imx93-frdm-labs.pdf](yocto-imx93-frdm-labs.pdf) | [yocto-imx93-frdm-labs.tar.xz](yocto-imx93-frdm-labs.tar.xz) |
| STM32MP1 | [yocto-stm32mp1-labs.pdf](yocto-stm32mp1-labs.pdf) | [yocto-stm32mp1-labs.tar.xz](yocto-stm32mp1-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
