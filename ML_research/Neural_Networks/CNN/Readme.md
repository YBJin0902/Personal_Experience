# 卷積神經網路（Convolutional Neural Network，CNN）

## 介紹

當一張圖裡的垂直邊緣往右移，邊緣本身的形狀大致相同，差別在它落在哪幾個像素。**卷積神經網路**（CNN）會用同一組小權重反覆掃過各個位置，所以一組能找邊緣的權重也能在新位置做相同的檢查。

### 一個視窗對應輸出的一格

以 `3 × 3` 卷積核為例，先取一塊 `3 × 3` 的輸入小視窗，把九個像素與九個權重逐項相乘後加總。總和就是輸出特徵圖的一格。移動視窗時會沿用這組權重。若同一層用 16 組不同的核，就會產生 16 張特徵圖，可讓後續層組合邊緣、紋理等反應。

### 核的數值以及視窗怎麼走

教材可以先手寫一組找垂直邊緣的權重，實際訓練通常由分類或迴歸的損失更新這些權重。卷積核尺寸控制一次看到的鄰域，步長控制每次移幾格，補零控制邊界如何處理。彩色影像的一個核還會同時跨過輸入的各個色彩通道。 [Keras Conv2D 說明](https://keras.io/api/layers/convolution_layers/convolution2d/)

### 在 GIF 中看視窗跨過邊緣

![三乘三的綠框從左往右跨過影像的暗亮交界，右側特徵圖逐格填入 0、3、3、0](./intro.gif)

這個核每列都是 `[-1, 0, 1]`。視窗完全落在暗區或亮區時，左右兩邊的貢獻抵銷，結果為 0。跨過暗亮交界時，每列會由右邊的亮值提供 1，三列相加得到 3。右側綠框顯示這次總和寫到特徵圖的哪一格。

## 架構

```mermaid
flowchart LR
    I["影像 H × W × C"] --> A["Conv2D 與 ReLU"]
    A --> B["池化或跨步降低空間解析度"]
    B --> C["再擷取更大範圍的特徵"]
    C --> G["全域平均池化"]
    G --> O["Dense 分類輸出"]
```

卷積層的每個濾波器產生一張輸出特徵圖。池化可壓縮空間尺寸。全域平均池化將每個通道的一整張特徵圖縮成一個數值，再送給分類層。

## 原理與說明

一個卷積核會與目前視窗的資料做逐元素相乘和加總，再移到下一個位置。`stride` 控制每次位移，`padding` 控制邊界如何填補。若採 `32 × 32 × 3` 的輸入、`3 × 3` 卷積核、16 個濾波器、步長 1 且採 `valid`，輸出尺寸為 `30 × 30 × 16`。這層含偏置時共有 `(3 × 3 × 3 + 1) × 16 = 448` 個參數。 [Keras Conv2D 層](https://keras.io/api/layers/convolution_layers/convolution2d/)

| 實作 | 單筆輸入範例 | 卷積核移動方向 | 用途 |
| --- | --- | --- | --- |
| 1D CNN | `256 個時間步 × 3 軸` | 沿時間軸 | 擷取振動波形短時間內的變化。 |
| 2D CNN | `128 高 × 128 寬 × 3 色彩通道` | 沿影像的高度與寬度 | 擷取面板上局部亮斑與條紋。 |

## 從一個視窗算出一格特徵圖

![六乘六的灰階輸入、三乘三垂直邊緣卷積核與四乘四輸出，綠框對應同一次卷積](./study-plot.png)

左圖把亮度表示為 0 和 1。左側三欄為暗，右側三欄為亮。中央是用來找垂直亮度變化的示意卷積核，每列權重為 `[-1, 0, 1]`。右圖的格子是逐位置計算的輸出強度。索引從 0 開始，綠框把輸入第 1 到 3 列、第 1 到 3 欄的視窗對應到輸出 `(1,1)`。

1. 綠框每一列的輸入是 `[0, 0, 1]`。與權重逐項乘起來並相加，得到 `0 × (−1) + 0 × 0 + 1 × 1 = 1`。
2. 三列加總得到 3。視窗完全落在暗區或亮區時，左右的貢獻會抵銷，輸出為 0。
3. 視窗用步長 1 且沒有補零，6 個位置中有 `6 − 3 + 1 = 4` 個合法起點，所以輸出為 `4 × 4`。實作的卷積層會對每個輸出位置沿用同一組核參數。

### 實際影像上的位置與解析度

同一個垂直邊緣往左或往右移動，特徵圖上的反應也會跟著移動。在瑕疵檢測裡，可用淺層特徵圖查亮斑或條紋是否還留下反應。若將步長提高到 2，特徵圖的相鄰位置會看間隔兩格的視窗，解析度因此較低。池化也會丟掉局部位置細節。用多種大小的瑕疵影像測試，可以找出快速降採樣會漏掉哪些細小異常。

## 應用實例與用法

### 從聲譜圖辨識環境聲音

Piczak 的研究將短音訊轉成對數 mel 聲譜圖，把時間與頻率當成平面上的兩個座標，讓 2D CNN 在這個平面上學習聲音的局部型態。論文也把聲譜隨時間的變化作為第二個輸入通道。短暫的聲響與持續的背景聲會在聲譜上留下不同的形狀。 [Piczak 的環境聲音 CNN 論文](https://www.karolpiczak.com/papers/Piczak2015-ESC-ConvNet.pdf)

1. 將錄音切段，轉成固定的取樣率與聲譜尺寸。將波形的聲音類別對應到聲譜圖，讓分類頭輸出各音類分數。
2. 採原始錄音或資料集提供的分組做驗證。同一段錄音切出的相鄰片段應留在同一個切分。
3. 看混淆矩陣找出常被混淆的聲音，再檢查裁切、頻率解析度和卷積視窗是否保留了可辨識的聲紋。

## 可直接執行的 Python 範例

先安裝 `python -m pip install torch`，即可在 CPU 執行。綠框圖的 6 × 6 影像當成待判樣本。訓練資料沿用「左暗右亮」的垂直邊緣，另外用「上暗下亮」生成水平類別，再改變邊緣位置、亮度與雜訊。[PyTorch 安裝文件](https://docs.pytorch.org/get-started/locally/)

```python
import torch
from torch import nn

torch.manual_seed(42)
torch.set_num_threads(1)


def make_images(count, seed):
    generator = torch.Generator().manual_seed(seed)
    labels = torch.arange(count) % 2  # 0 垂直，1 水平
    images = torch.zeros(count, 1, 6, 6)
    for row, label in enumerate(labels):
        edge = int(torch.randint(2, 5, (), generator=generator))
        intensity = 0.6 + 0.4 * torch.rand((), generator=generator)
        if label.item() == 0:
            images[row, 0, :, edge:] = intensity
        else:
            images[row, 0, edge:, :] = intensity

    noise = 0.09 * torch.randn(images.shape, generator=generator)
    return (images + noise).clamp(0, 1), labels


x_train, y_train = make_images(96, seed=11)
x_test, y_test = make_images(48, seed=12)
channels = 6
model = nn.Sequential(
    nn.Conv2d(1, channels, kernel_size=3),
    nn.ReLU(),
    nn.AdaptiveAvgPool2d((2, 2)),
    nn.Flatten(),
    nn.Linear(channels * 4, 2),
)
loss_fn = nn.CrossEntropyLoss()
optimizer = torch.optim.Adam(model.parameters(), lr=0.02)

model.train()
for _ in range(100):
    optimizer.zero_grad()
    loss = loss_fn(model(x_train), y_train)
    loss.backward()
    optimizer.step()

query = torch.zeros(1, 1, 6, 6)
query[:, :, :, 3:] = 1
model.eval()
with torch.inference_mode():
    predictions = model(x_test).argmax(dim=1)
    accuracy = (predictions == y_test).float().mean().item()
    orientation = ["垂直", "水平"][model(query).argmax(dim=1).item()]
    print(f"獨立測試準確率 {accuracy:.3f}")
    print("圖中影像的分類", orientation)
    print("卷積輸出形狀", tuple(model[0](query).shape))
```

- `kernel_size=3` 對應圖上的 3 × 3 視窗，`stride` 預設為 1，`padding` 預設為 0。圖中輸入產生 4 × 4 特徵圖。改卷積核時，先確認輸出仍有足夠空間讓池化保留位置資訊。
- `channels` 決定同一層能學習多少種特徵。可比較 `3、6、12`，程式會讓分類層跟著使用相容的輸入維度。
- `lr` 與迭代次數可在驗證資料上一起比較。此例的測試資料重新抽取位置與雜訊，評估重點是同類邊緣在新影像中的判斷能力。
