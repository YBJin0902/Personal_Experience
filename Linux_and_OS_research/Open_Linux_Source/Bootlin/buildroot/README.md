# 用 Buildroot 建立系統映像檔

把工具鏈、核心及應用程式整合成可重建的系統。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/buildroot/) · [buildroot-slides.pdf](buildroot-slides.pdf)

## 建議閱讀順序

1. 從開發板預設設定（defconfig）開始，找出工具鏈、核心與根檔案系統的設定位置。
2. 檢查建置結果時，分清楚主機工具、編譯用的標頭與函式庫，以及要寫入開發板的映像檔。
3. 接著看如何新增套件、設定相依性，再把自己的應用程式放入根檔案系統。

## 實驗教材

依平台選一組手冊與實驗檔即可。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| BeagleBone Black | [buildroot-bbb-labs.pdf](buildroot-bbb-labs.pdf) | [buildroot-bbb-labs.tar.xz](buildroot-bbb-labs.tar.xz) |
| STM32MP1 | [buildroot-stm32mp1-labs.pdf](buildroot-stm32mp1-labs.pdf) | [buildroot-stm32mp1-labs.tar.xz](buildroot-stm32mp1-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
