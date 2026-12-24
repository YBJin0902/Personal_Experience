# 嵌入式 Linux 系統安全

理解從開機映像檔到使用者程式的信任關係。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/security/) · [security-slides.pdf](security-slides.pdf)

## 建議閱讀順序

1. 先讀威脅模型和基本概念，列出裝置上要保護的資料、程式及可能的修改途徑。
2. 再讀開機驗證與 FIT 映像檔簽章，確認每個階段由誰驗證下一階段。
3. 最後看使用者空間的權限限制、軟體物料清單（SBOM）與更新管理，追蹤系統裡有哪些元件。

## 實驗教材

先讀手冊的實驗環境說明，再準備配套檔。

| 平台 | 實驗手冊 | 配套檔 |
| --- | --- | --- |
| FRDM-IMX93 | [security-imx93-frdm-labs.pdf](security-imx93-frdm-labs.pdf) | [security-imx93-frdm-labs.tar.xz](security-imx93-frdm-labs.tar.xz) |

[回 Bootlin 課程目錄](../README.md)
