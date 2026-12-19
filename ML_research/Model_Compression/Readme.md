# 模型壓縮（Model Compression）

## 簡介

模型壓縮的目標，是在可接受的預測效能下，降低模型部署時需要的儲存空間、記憶體、運算時間或電力。以板端推論為例，模型檔要能放進 Flash 或檔案系統，推論時的中間張量要能放進 RAM，整套流程還要趕在下一筆感測資料進來前完成。

量化（Quantization）改變數值的表示精度，剪枝（Pruning）減少權重或通道，知識蒸餾（Knowledge Distillation）則用教師模型的輸出訓練較小的學生模型。這三種方法可以各自使用，也可以結合，例如先蒸餾出小模型，再對學生模型做 INT8 量化。

評估時，先保留原模型的表現當基準，再用相同的測試資料和部署條件比較壓縮前後。

| 指標 | 怎麼看 |
| --- | --- |
| 任務表現 | 分類可以看各類召回率、混淆矩陣或準確率。數值預測可以看 MAE。 |
| 模型大小 | 比較實際部署檔案的位元組數。檔案可能同時含權重、圖結構與量化參數。 |
| 峰值 RAM | 量測推論時的輸入、輸出、中間張量與執行環境占用。 |
| 推論延遲 | 在同一塊目標板上，以相同輸入尺寸和量測範圍做比較。 |

## 量化（Quantization）

### 介紹與架構

以整數量化為例，可以將 FP32 權重與部分張量轉成 INT8 表示。FP32 和 INT8 的權重元素分別使用 4 和 1 個位元組，因此同樣數量的純權重在理論上可縮至四分之一。完整模型的縮減幅度取決於其他張量、檔案格式及量化參數。板端延遲則取決於目標硬體與 runtime 能否執行對應的整數算子。 [LiteRT 訓練後量化](https://developers.google.com/edge/litert/conversion/tensorflow/quantization/post_training_quantization)

```mermaid
flowchart LR
    M["訓練完成的 FP32 模型"] --> C["校正啟用值範圍並估計量化參數"]
    D["代表性輸入樣本"] --> C
    C --> Q["轉換為整數模型"]
    Q --> V["用保留資料比較預測"]
    V --> T["部署後比對板端輸出與延遲"]
```

### 原理與用法

常見的整數仿射量化用比例（scale）`s` 和零點（zero point）`z` 表示浮點值。`s` 是相鄰整數對應的浮點步距，`z` 是浮點零在整數張量中的編碼。量化會取到最接近的整數，超出範圍的值會裁切到可表示的端點。

$$
q=\operatorname{clip}\!\left(\operatorname{round}\!\left(\frac{x}{s}\right)+z,\ q_{\min},q_{\max}\right)
\qquad
\hat{x}=s(q-z)
$$

例如 $x=0.26$、$s=0.1$、$z=-3$。先將 $0.26/0.1$ 取整得到 3，再加上零點得到 $q=0$。還原後 $\hat{x}=0.30$，絕對誤差是 0.04。整個張量共用一組參數稱為逐張量量化。卷積權重也可依輸出通道使用各自的比例，讓數值分布不同的通道保留各自的解析度。 [LiteRT 8 位元量化規格](https://developers.google.com/edge/litert/conversion/tensorflow/quantization/quantization_spec)

| 作法 | 怎麼做 | 適用情境 |
| --- | --- | --- |
| 訓練後量化（PTQ） | 先訓練原模型，再做格式轉換。全整數 PTQ 會用代表性樣本估計啟用值的數值範圍。 | 手上已有模型，要先評估轉成整數後的表現。 |
| 量化感知訓練（QAT） | 在訓練或微調期間模擬量化的取整與裁切，最後再匯出整數模型。 | PTQ 的誤差超過任務允許範圍，且可以再訓練或微調。 |

PTQ 的代表性資料負責校正數值範圍。保留的測試資料負責評估模型轉換後的表現。代表性資料應涵蓋實際推論會遇到的明暗或其他變化，前處理也要與部署時一致。 [LiteRT 訓練後量化](https://developers.google.com/edge/litert/conversion/tensorflow/quantization/post_training_quantization) · [TensorFlow 量化感知訓練](https://www.tensorflow.org/model_optimization/guide/quantization/training)

### FPGA 分區背光 CNN 的量化實例

在分區背光 CNN 的訓練後量化程式裡，先將已訓練的 Keras 模型交給 TFLite 轉換器，再從訓練特徵提供代表性樣本。程式將算子限制在整數版本，並設定匯出模型的外部輸入與輸出為 `UINT8`。匯出的張量表可以看到 `INT8` 的卷積權重、`INT32` 的偏置，以及各張量的 scale 和 zero point。 [PTQ 轉換程式](../../Xilinx_research/workspace/CNN-FPGA-Calculate/model/zone-hdr-cnn/quantize_zone_cnn_v2_ptq.py) · [量化張量表](../../Xilinx_research/workspace/CNN-FPGA-Calculate/model/zone-hdr-cnn/model/zone_cnn_v2_int8_ptq/tensor_quantization.csv)

驗證時可先用相同畫面的分區特徵比較浮點模型與量化模型的背光值差異，接著依實際硬體設計的輸入、輸出規格比對板端結果。檢查個別張量時，要一起核對 dtype、scale、zero point 和通道順序。

## 剪枝（Pruning）

### 介紹與架構

剪枝會依重要度挑出可移除的權重或網路結構。常用起點是看權重的絕對值，或用整個通道的權重範數當分數，將分數較低的部分優先移除。剪枝後可用原訓練資料微調，讓剩餘權重重新適應，再比較驗證表現。 [PyTorch 剪枝教學](https://docs.pytorch.org/tutorials/intermediate/pruning_tutorial.html)

```mermaid
flowchart TD
    M["訓練完成的模型"] --> S["計算權重或通道的重要度"]
    S --> P{"選擇剪枝粒度"}
    P -->|單一權重| U["用遮罩將選定權重設為零"]
    P -->|完整通道| C["縮小該層及後續層的對應維度"]
    U --> F["微調並驗證任務表現"]
    C --> F
    F --> E["匯出並量測部署效能"]
```

### 原理與用法

| 類型 | 做法 | 部署時要看什麼 |
| --- | --- | --- |
| 非結構化剪枝（Unstructured Pruning） | 逐一將低重要度權重設為零，張量形狀維持原本大小。 | 稀疏儲存可省檔案空間。推論端若支援該稀疏格式與算子，才有機會跳過零值運算。 |
| 結構化剪枝（Structured Pruning） | 依整個通道、濾波器等結構挑選移除對象。重建模型時實際刪除對應的張量維度。 | 對以通道剪枝的卷積模型，要同步調整下游層的輸入通道，並確認相加分支的輸出維度仍相容。 |

例如將權重向量 `[-0.8, 0.03, 0.5, -0.02]` 中絕對值最小的兩個值設為零，會得到 `[-0.8, 0, 0.5, 0]`，稀疏率為 50%。這個比例描述零值占比。要知道部署後省了多少空間與時間，還要看實際匯出的格式和 runtime。 [TensorFlow 權重剪枝](https://www.tensorflow.org/model_optimization/guide/pruning)

### 面板瑕疵 CNN 的通道剪枝實例

假設面板瑕疵分類器的一層 `3 × 3` 卷積有 16 個輸入通道、32 個輸出通道。用結構化剪枝移除 8 個輸出通道並重建模型後，這一層的權重數從 `3 × 3 × 16 × 32 = 4,608` 降到 `3 × 3 × 16 × 24 = 3,456`，減少 25%，此處以權重計算。下一層卷積也要把對應的輸入通道從 32 改成 24。

可先在驗證集比較保留不同通道數時的瑕疵召回率，選定配置後再到目標板量測延遲。若驗證結果顯示小亮斑特別容易漏判，可以檢查高解析度的早期層剪掉了多少通道，再回到驗證集比較。

## 知識蒸餾（Knowledge Distillation）

### 介紹與架構

知識蒸餾讓較小的學生模型（Student）在訓練時同時學習真實標籤與已訓練教師模型（Teacher）的預測分布。真實標籤告訴學生正確類別，教師的分布則帶出它對其他類別的相對判斷。部署時使用學生模型獨立推論。 [知識蒸餾原始論文](https://arxiv.org/abs/1503.02531)

```mermaid
flowchart TD
    X["同一筆訓練輸入"] --> A["已訓練且固定的教師模型"]
    X --> B["待訓練的學生模型"]
    A --> C["教師 logits 經溫度 T 得到軟標籤"]
    B --> D["學生 logits 經同一溫度 T"]
    C --> K["蒸餾損失"]
    D --> K
    B --> S["學生以溫度 1 輸出"]
    Y["真實類別"] --> H["分類損失"]
    S --> H
    K --> L["加權合併兩項損失"]
    H --> L
    L -->|更新權重| B
```

### 原理與用法

把分類模型在 softmax 前的分數稱為 logits。蒸餾時先將 logits 除以溫度 $T$，再用 softmax 得到分布。當 $T>1$，通常會使各類別機率較平滑，讓學生也學到教師如何區分次要候選類別。

$$
p_i^{(T)}=\frac{\exp(z_i/T)}{\sum_j\exp(z_j/T)}
$$

學生的訓練損失可以將硬標籤交叉熵與軟分布之間的 KL 散度加權合併。常見寫法中，$\alpha$ 控制蒸餾損失的權重，$T^2$ 補償溫度對蒸餾梯度尺度的影響。

$$
\mathcal L=(1-\alpha)\,\mathrm{CE}(y,p_{\mathrm{student}}^{(1)})
+\alpha T^2\,\mathrm{KL}(p_{\mathrm{teacher}}^{(T)}\Vert p_{\mathrm{student}}^{(T)})
$$

例如某筆顏色量測的標籤是紅色，教師對紅、橙、綠的軟分布為 `[0.64, 0.30, 0.06]`。學生除了學習把紅排在第一，也能學到教師對這筆資料給橙色的分數高於綠色。 [知識蒸餾原始論文](https://arxiv.org/abs/1503.02531)

### 面板色彩辨識的蒸餾實例

可用現有的 20 個殘差區塊網路當教師，使用較小的 MLP 當學生。兩個模型都接收 `X、Y、Lv、x、y` 五個量測特徵，訓練時需對齊輸出類別順序，並能取到 softmax 前的 logits。先訓練教師並固定權重，再用相同訓練樣本的教師分布與真實顏色訓練學生。 [教師網路架構](../../RockChip_research/workspace/NPU/host-pc-model/ResNet-20L.py) · [學生網路架構](../../RockChip_research/workspace/NPU/host-pc-model/MLP.py)

要衡量蒸餾效果，可以讓同一種 MLP 分別採一般監督式訓練和蒸餾訓練，再用相同的保留面板比較各顏色的召回率。最後量測學生模型在目標裝置的大小、RAM 占用和推論延遲。
