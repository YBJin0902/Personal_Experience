# 殘差網路（Residual Network，ResNet）

## 介紹

深層網路會把同一筆資料交給許多層接續處理。假如前面已提取出有用的特徵，下一個區塊可能只需要修正一小部分。**ResNet**在區塊裡加一條捷徑，把原輸入直接送到後面的相加點，再加上主分支算出的變化。

### 同一筆輸入有兩條路

- **捷徑**送出原值 $x$，或是在形狀變動時送出投影後的值。
- **主分支**用若干卷積或全連接運算算出修正量 $F(x)$。
- **相加**在兩路的同一個位置做加法。兩路形狀相容時，基本形式就是 $H(x)=x+F(x)$。

重點是主分支可以專注表達「要對輸入改多少」。當 $F(x)$ 接近零時，區塊相加的結果接近原有特徵。訓練時，梯度也可以經過捷徑和主分支回到較前面的層。若主分支把空間尺寸或通道數更改了，捷徑需要相應投影，才能讓加法對齊。 [He 等人的 ResNet 原始論文](https://arxiv.org/abs/1512.03385)

### 在 GIF 中把兩條路的數值加起來

![先畫捷徑 x，再畫殘差分支 F(x)，最後顯示兩者相加形成輸出](./intro.gif)

先看 $x=1$。灰色捷徑回傳 1，紫色主分支回傳 0.25，藍色的相加結果就是 1.25。若一個區塊接到的是 64 維向量，加法會在對應的 64 個位置一一進行。這個例子只取一維，便於讀出兩路對同一位置的貢獻。

## 架構

這張圖以面板辨識程式中的全連接殘差區塊為例。每次相加的兩路向量維度相同。 [面板辨識殘差網路原始碼](../../../RockChip_research/workspace/NPU/host-pc-model/ResNet-10L.py)

```mermaid
flowchart LR
    X["輸入 x"] --> A["Dense 與 ReLU"]
    A --> D["Dropout"]
    D --> B["線性 Dense，得到 F(x)"]
    B --> C["Add"]
    X -->|捷徑| C
    C --> Y["ReLU 後送到下一區塊"]
```

## 原理與說明

相加時，基本形式是 $y=x+F(x)$。若 $x=(3,5)$，而區塊的變換 $F(x)=(-1,2)$，相加會得到 $(2,7)$。如果尺寸不一致，可以先用投影把捷徑調成與主分支相同的尺寸。影像 CNN 常用 `1 × 1` 卷積做通道投影，並依需要對齊空間尺寸。

反向傳播時，相加讓梯度可以沿捷徑回到較前面的層。是否增加區塊數，可以一起看驗證表現、訓練收斂與部署資源。

## 把捷徑和殘差分開畫出來

![左圖是捷徑 x 與區塊輸出 H，右圖是兩者之差 F(x)](./study-plot.png)

假設這個區塊要表達 $H(x)=x+0.25x^2$。左圖灰線是捷徑 $x$，藍線是期望的相加輸出，兩者在同一個 $x$ 上的垂直差距，就是右圖的 $F(x)=0.25x^2$。在圖上的 $x=1$，捷徑提供 1，主分支提供 0.25，得到 $H(1)=1.25$。當輸入接近 0，差距也接近 0，表示這一段主要沿用原特徵。

### 對應到多維張量與梯度

全連接區塊若由 `64 維 → 64 維 → 64 維`，主分支和捷徑可以逐元素相加。若改成不同通道數，例如 `64 → 128`，可在捷徑加上投影，把兩路對齊到 128 維。卷積模型還需核對批次以外的空間與通道維度。

對圖示的一維區塊，$\mathrm{d}H/\mathrm{d}x=1+\mathrm{d}F/\mathrm{d}x$。其中 1 來自捷徑。在 $x=1$ 時，主分支的導數是 0.5，完整區塊的導數是 1.5。這說明誤差訊號如何沿兩條路徑加回。分析實際模型時，應依相加後的啟用函數與各分支的計算一起追蹤。

## 應用實例與用法

### 用深層卷積模型辨識自然照片

He 等人在 ImageNet 上比較帶捷徑的殘差模型與一般深層網路，將照片分類到物體類別。它的輸入是影像，殘差區塊在卷積特徵圖上保留捷徑與主分支，最後再匯整特徵來分類。論文也展示這些特徵可用在 COCO 物體偵測。 [ResNet 的 ImageNet 與 COCO 實驗](https://arxiv.org/abs/1512.03385)

1. 若有較小的相片分類資料集，可以用已訓練的 ResNet 當作特徵抽取器，將最後的分類層改成自己的類別數。
2. 先訓練分類層，再用驗證資料決定要不要解凍較後面的殘差區塊微調。用保留照片觀察各類召回率和經常混淆的類別。
3. 若要在邊緣裝置上執行，可在同樣的輸入大小下比較較淺和較深的版本，將準確率、模型大小和每張圖的推論延遲一起記錄。

## 可直接執行的 Python 範例

先安裝 `python -m pip install torch`，即可在 CPU 執行。輸入沿用圖上的 280 個座標，目標是圖中的 $H(x)=x+0.25x^2$。每五個座標保留一個測試點，讓模型學習同一範圍內位置之間的插值。

```python
import torch
from torch import nn

torch.manual_seed(42)
torch.set_num_threads(1)


class ResidualRegressor(nn.Module):
    def __init__(self, width=16, use_skip=True):
        super().__init__()
        self.branch = nn.Sequential(nn.Linear(1, width), nn.Tanh(), nn.Linear(width, 1))
        self.use_skip = use_skip

    def forward(self, features):
        residual = self.branch(features)
        return features + residual if self.use_skip else residual


features = torch.linspace(-2.0, 2.0, 280).reshape(-1, 1)
targets = features + 0.25 * features.square()
test_rows = torch.arange(len(features)) % 5 == 0
x_train, y_train = features[~test_rows], targets[~test_rows]
x_test, y_test = features[test_rows], targets[test_rows]

model = ResidualRegressor(width=16, use_skip=True)
loss_fn = nn.MSELoss()
optimizer = torch.optim.Adam(model.parameters(), lr=0.02)
model.train()
for _ in range(450):
    optimizer.zero_grad()
    loss = loss_fn(model(x_train), y_train)
    loss.backward()
    optimizer.step()

query = torch.tensor([[1.0]])
model.eval()
with torch.inference_mode():
    prediction = model(query).item()
    residual = model.branch(query).item()
    mae = (model(x_test) - y_test).abs().mean().item()
    print(f"測試 MAE {mae:.4f}")
    print(f"x=1 時，主分支輸出 {residual:.4f}，模型輸出 {prediction:.4f}")
```

- `width` 是主分支隱藏層的寬度。可比較 `4、8、16`，觀察同一切分的曲線誤差。
- 同一份資料和亂數種子下，可將 `use_skip` 設為 `False` 跑一次，再比較兩種架構的損失與測試誤差。啟用捷徑時，圖上 $x=1$ 的主分支目標約為 0.25，完整模型的目標約為 1.25。
- 真正的多通道殘差區塊也需要對齊相加的形狀。本例使用一維輸入與輸出，主分支天然和捷徑相容。
