# Linux 圖形與顯示系統

從一張畫面的產生過程，理解繪圖與顯示硬體的分工。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/graphics/) · [graphics-slides.pdf](graphics-slides.pdf)

## 建議閱讀順序

1. 先看像素格式、解析度、每列位元組數與 framebuffer，理解一張畫面如何存放在記憶體。
2. 接著讀 DRM/KMS，沿著 plane、CRTC、encoder、connector 追到螢幕。
3. 最後看繪圖、緩衝區共享與合成器，釐清誰產生畫面、誰決定顯示時機。

[回 Bootlin 課程目錄](../README.md)
