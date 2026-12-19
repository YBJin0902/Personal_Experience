# 循環神經網路（Recurrent Neural Network，RNN）

## 介紹

兩台機器目前都是 60 °C。如果 A 剛從 50 °C 升上來，B 則從 70 °C 降下來，單看最後一個讀值會看不到兩者的方向差異。**循環神經網路**（RNN）每讀到一次量測，就同時考慮這筆輸入和已讀序列的摘要。這個摘要叫作**隱藏狀態**。

### 每個時間步如何更新

從初始狀態 $h_0$ 開始。每次讀到 $x_t$ 時，模型用一組權重混合 $x_t$ 與前一步 $h_{t-1}$，再經過啟用函數得到新的 $h_t$。同一組更新規則在整段序列重複使用。若每個時間步只有一筆溫度，輸入可是一列溫度值。若還有振動、電流，每步就輸入一個向量。隱藏狀態也可以由多個數字組成。

### 何時輸出結果

判整段機台狀態時，可以先讀完視窗，再把最後的 $h_t$ 交給分類層。要逐秒做判斷時，可以每步都把 $h_t$ 傳給同一個輸出層。訓練透過序列的預測誤差學出狀態裡應保留哪些資訊，前幾步的影響可一路傳到後面。基本 RNN 經過很多次更新後，早期差異的影響可能已很小。 [PyTorch 序列模型教學](https://docs.pytorch.org/tutorials/beginner/nlp/sequence_models_tutorial.html)

### 在 GIF 中讀兩段歷史的差別

![逐步畫出序列 A 與 B 的隱藏值，第 4 步後兩段當前輸入已相同](./intro.gif)

前 3 步兩段輸入不同，第 4 步兩者的 $x_t$ 都為 0。此時 A 的前一狀態約為 -0.74，B 的前一狀態約為 0.80。即使當前輸入相同，兩個新的隱藏狀態仍約為 -0.45 和 +0.48。後面幾步繼續讀到相同數值後，兩條狀態曲線才逐漸接近。

## 架構

```mermaid
flowchart LR
    Z["初始狀態 h0"] --> A["時間步 1"]
    X1["輸入 x1"] --> A
    A -->|h1| B["時間步 2"]
    X2["輸入 x2"] --> B
    B -->|h2| C["時間步 3"]
    X3["輸入 x3"] --> C
    C -->|h3| O["視窗的分類結果"]
```

三個時間步共用同一組 RNN 權重。圖中的任務在視窗末端輸出一個類別。若任務是每秒標註狀態，也可以把每個時間步的隱藏狀態送入同一個分類頭。

## 原理與說明

基本 RNN 可以用以下方式更新隱藏狀態。

$$
h_t=\tanh(W_xx_t+W_hh_{t-1}+b)
$$

當 $x_t$ 相同，$h_{t-1}$ 不同仍會產生不同輸出。例如兩段資料最後的溫度都為 60 °C，但一段持續升溫、另一段正在降溫，隱藏狀態可以保留這兩段先前的變化。訓練會把序列展開並沿各時間步回傳梯度，也就是隨時間反向傳播（BPTT）。當時間跨度很長時，梯度可能過小或過大，影響基本 RNN 學習遠距變化。 [Keras SimpleRNN 層](https://keras.io/api/layers/recurrent_layers/simple_rnn/)

## 用時間序列看前一刻的狀態

![上下圖比較序列 A、B 的輸入和隱藏狀態，第 4 步後輸入相同但狀態仍不同](./study-plot.png)

上圖是兩段示意量測，下圖用同一組 RNN 權重產生的隱藏狀態。淡色區域從第 4 步開始，兩段輸入依序都是 `0、0.3、0.5`。以初始狀態 0 和更新式 $h_t=\tanh(0.8x_t+0.65h_{t-1})$ 計算，可得到以下數值。

| 時間步 | 輸入 A | 輸入 B | 隱藏狀態 A（約） | 隱藏狀態 B（約） |
| --- | ---: | ---: | ---: | ---: |
| 3 | -0.5 | 0.7 | -0.739 | 0.803 |
| 4 | 0 | 0 | -0.446 | 0.479 |
| 5 | 0.3 | 0.3 | -0.050 | 0.502 |
| 6 | 0.5 | 0.5 | 0.352 | 0.621 |

以 A 的第 4 步為例，當前輸入是 0，因此 $h_4=\tanh(0.65\times(-0.739))\approx-0.446$。B 的上一狀態為正，結果仍為正。新輸入持續相同後，這兩條狀態曲線才逐漸靠攏。

### 觀察時間窗長度與狀態初始化

在視窗分類中，如果重點是前一分鐘的變化，可以用 60 個時間步組成一筆輸入，再使用最後一個隱藏狀態。比較 30、60 和 120 步時，要看長視窗是否讓分類更準，也要量測推論時間。部署時若改成串流並跨視窗延續狀態，需要定義何時初始化，例如換機台、重新開機或中間資料中斷時。

## 應用實例與用法

### 預測下一個詞並調整語音辨識候選

Mikolov 等人的 RNN 語言模型逐詞讀取句子，將前文摘要保存在隱藏狀態，並估計下一個詞的機率。論文將語言模型用到語音辨識。當聲音相近的候選詞都能和音訊配上時，字詞串在前文下有多自然，就可以成為候選排序的其中一項分數。 [Mikolov 等人的 RNN 語言模型論文](https://www.isca-archive.org/interspeech_2010/mikolov10_interspeech.html)

1. 用逐詞輸入與下一詞標籤建立訓練資料。例如餵入句子的前三個詞，預測第 4 個詞，再向後移一格。
2. 用保留文本的困惑度（perplexity）評估模型給實際下一詞的機率。用於語音辨識候選排序時，可以再查看重排後的詞錯誤率。
3. 若要了解模型怎麼利用前文，可用不同句首接上同一個當前詞，比較下一詞機率的變化。這和下方的雙序列圖使用相同的判讀方式。

## 可直接執行的 Python 範例

先安裝 `python -m pip install torch`，即可在 CPU 執行。以下用圖中的 A、B 兩段序列作為模板，只對前三個時間步加雜訊。後三個時間步都維持相同，用來檢查分類器是否利用了前面幾步的差異。

```python
import torch
from torch import nn

torch.manual_seed(42)
torch.set_num_threads(1)
templates = torch.tensor([
    [-1.0, -1.0, -0.5, 0.0, 0.3, 0.5],
    [1.0, 1.0, 0.7, 0.0, 0.3, 0.5],
])


def make_sequences(count, seed):
    generator = torch.Generator().manual_seed(seed)
    labels = torch.arange(count) % 2
    values = templates[labels].clone()
    values[:, :3] += 0.17 * torch.randn(count, 3, generator=generator)
    return values.unsqueeze(-1), labels


x_train, y_train = make_sequences(96, seed=11)
x_test, y_test = make_sequences(48, seed=12)
hidden_size = 8
rnn = nn.RNN(input_size=1, hidden_size=hidden_size, batch_first=True)
classifier = nn.Linear(hidden_size, 2)
optimizer = torch.optim.Adam([*rnn.parameters(), *classifier.parameters()], lr=0.03)
loss_fn = nn.CrossEntropyLoss()


def logits(sequences):
    _, hidden = rnn(sequences)
    return classifier(hidden[-1])


rnn.train()
classifier.train()
for _ in range(80):
    optimizer.zero_grad()
    loss = loss_fn(logits(x_train), y_train)
    loss.backward()
    optimizer.step()

rnn.eval()
classifier.eval()
with torch.inference_mode():
    predictions = logits(x_test).argmax(dim=1)
    accuracy = (predictions == y_test).float().mean().item()
    template_predictions = logits(templates.unsqueeze(-1)).argmax(dim=1)
    print(f"獨立測試準確率 {accuracy:.3f}")
    print("圖中 A、B 的分類索引", template_predictions.tolist())
```

批次形狀為 `樣本數 × 6 × 1`，先讀六個時間步，再由最後一層的隱藏狀態判定類別。圖中用手定係數追蹤單一隱藏值，程式中則會學出 `hidden_size` 個隱藏值。

- `hidden_size` 可試 `4、8、16`，用驗證資料看較少單元是否能保留足夠的歷史資訊。
- `num_layers` 可增加循環層數。本例讀取 `hidden[-1]`，所以接到分類層的是最上層狀態。
- 想檢查記憶跨度，可把後段相同的輸入延長，並同步調整資料生成與測試。若兩類的差異離預測時點更遠，應觀察準確率是否下降。
