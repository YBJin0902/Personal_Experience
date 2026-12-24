# 嵌入式 Linux 音訊

沿著一段聲音資料理解應用程式與音訊硬體的介面。

## 出處

[Bootlin 官方課程教材目錄](https://bootlin.com/doc/training/audio/) · [audio-slides.pdf](audio-slides.pdf)

## 建議閱讀順序

1. 先看取樣率、位元深度、聲道與 PCM 資料格式，算出每秒要傳送多少資料。
2. 再讀 ALSA，對照播放與錄音時，應用程式如何設定裝置及讀寫緩衝區。
3. 最後看 ASoC，分辨 CPU 音訊介面、codec 與板級連接各由哪一部分描述。

[回 Bootlin 課程目錄](../README.md)
