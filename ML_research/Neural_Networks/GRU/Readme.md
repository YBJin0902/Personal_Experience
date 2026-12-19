# 閘控循環單元（Gated Recurrent Unit，GRU）

## 介紹

一段序列突然出現新變化時，模型要決定是先等一下，保留原來的趨勢，還是很快採用新的狀態。**GRU**（閘控循環單元）將序列的資訊存放在隱藏狀態中，並在每一步用兩個閘門調整新的狀態。

### 先提案，再決定採用多少

1. **重置閘門**決定要用舊狀態的多少資訊來形成候選狀態。若重置比例較小，新候選會較少受到先前狀態的成分影響。
2. **更新閘門**比較舊狀態和候選狀態各要保留多少。依本頁使用的 PyTorch 記法，$z$ 是舊狀態的權重，$1-z$ 是候選狀態的權重。
3. **送出結果**。把兩個加權的值加起來得到目前的 $h_t$，同時將它傳到下一步。

閘門是每個維度都有的比例。訓練時，模型可以學會讓某些維度慢慢追蹤長時間變化，也讓另一些維度較快對新輸入反應。 [PyTorch GRU 公式與說明](https://docs.pytorch.org/docs/2.16/generated/torch.nn.GRU.html)

### 在 GIF 中看狀態追上候選值

![候選值從 0.2 跳到 0.8，兩種更新閘門以不同速度拉動隱藏狀態](./intro.gif)

舊狀態原本為 0.2。第 4 步的新候選值跳到 0.8 時，若 $z=0.2$，這一步保留兩成舊值並納入八成新值，得到 0.68。若 $z=0.8$，則得到 0.32。灰線是候選，橘線與藍線是兩種混合後的狀態。圖中先固定閘門，方便單獨比較更新速度。

## 架構

```mermaid
flowchart TD
    X["目前輸入與前一個隱藏狀態"] --> R["重置閘門 r"]
    X --> Z["更新閘門 z"]
    X --> C["計算候選隱藏狀態"]
    R --> C
    C --> M["用閘門混合前一狀態與候選狀態"]
    Z --> M
    H["前一個隱藏狀態"] --> M
    M --> N["新隱藏狀態，傳到下一步"]
```

## 原理與說明

重置閘門調整前一時刻的狀態在計算候選值時要參與多少。更新閘門決定前一狀態與候選狀態各保留多少。採 PyTorch 的記法，可將狀態更新寫成以下形式。 [PyTorch GRU 公式](https://docs.pytorch.org/docs/2.16/generated/torch.nn.GRU.html)

$$
h_t=z_t\odot h_{t-1}+(1-z_t)\odot\tilde{h}_t
$$

例如在一個維度上，若前一狀態為 0.4、候選值為 0.8，且更新閘門為 0.75，新的值是 `0.75 × 0.4 + 0.25 × 0.8 = 0.5`。在這個記法裡，更新閘門越接近 1，就保留越多前一狀態。移植權重時，需用同一筆輸入核對閘門順序、偏置與重置閘門的運算位置。 [Keras GRU 的 reset_after 設定](https://keras.io/api/layers/recurrent_layers/gru/)

## 用階躍輸入看新舊狀態如何混合

![候選值從 0.2 跳到 0.8 時，兩種更新閘門設定的狀態追蹤曲線](./study-plot.png)

灰色虛線是固定給定的候選值。在第 4 步，候選值從 0.2 跳到 0.8。以這頁的 PyTorch 記法，$z$ 是保留上一步狀態的比例。圖中將兩組 $z$ 固定，單獨觀察混合動作。實際模型的候選值還會根據輸入與重置閘門計算。

| 第 4 步設定 | 舊狀態的貢獻 | 候選狀態的貢獻 | 新狀態 |
| --- | ---: | ---: | ---: |
| $z=0.2$ | `0.2 × 0.2 = 0.04` | `0.8 × 0.8 = 0.64` | 0.68 |
| $z=0.8$ | `0.8 × 0.2 = 0.16` | `0.2 × 0.8 = 0.16` | 0.32 |

往後如果候選值都維持 0.8，兩條曲線都會逐步接近 0.8。橘線追蹤得快，藍線則用較多步保留過往狀態。若基準狀態突然受到單次雜訊干擾，較慢的狀態更新也可能減少短期變動對輸出的影響。

### 如何驗證長短變化

做振動序列預測時，可將誤差依啟動、停機、穩定運轉切開比較。有些設定在穩定段 MAE 很小，但在啟動瞬間落後很多步。若部署環境換了函式庫，將相同的輸入與初始狀態跑過一個時間步，核對中間閘門和 $h_t$。確認單步相符後再比對完整序列，可較快定位權重排列或閘門實作差異。

## 應用實例與用法

### 為機器翻譯的候選片語打分

Cho 等人在統計機器翻譯的研究中，以帶閘門的 RNN Encoder–Decoder 將來源片語編碼，再逐詞解碼成目標語言的片語。模型可以給已有候選片語一個條件機率，作為翻譯系統的一項額外分數。論文中的重置與更新閘門，就是理解 GRU 如何保留片語語境的好例子。 [Cho 等人的片語翻譯論文](https://aclanthology.org/D14-1179/)

1. 先把對齊的雙語片語轉成詞彙 ID。編碼器讀完整個來源片語，解碼器依編碼結果和先前的目標詞，預測下一個目標詞。
2. 比較同個來源片語的多個譯法時，可觀察模型如何累積各目標詞的機率。長度不同的候選還需注意分數是否要作長度調整。
3. 以留出的片語對比較模型分數，或在完整翻譯流程對照加入片語分數前後的翻譯評估。這個案例的 GRU 處理的是詞的順序，下方的可執行範例則用數值曲線讀出同樣的狀態更新效果。

## 可直接執行的 Python 範例

先安裝 `python -m pip install torch`，即可在 CPU 執行。用圖上的候選值階躍和狀態更新式生成訓練曲線。輸入每步的候選值與用來生成資料的保留比例，請模型預測接下來整段狀態數值。輸入的保留比例用來描述教學條件，GRU 內部的實際更新閘門由模型學習。

```python
import torch
from torch import nn

torch.manual_seed(42)
torch.set_num_threads(1)
steps = torch.arange(10)


def response_curves(retention, level, jump_step):
    candidate = torch.where(steps[None, :] >= jump_step[:, None], level[:, None], 0.2)
    previous_state = torch.full_like(retention, 0.2)
    states = []
    for current_candidate in candidate.unbind(dim=1):
        previous_state = retention * previous_state + (1 - retention) * current_candidate
        states.append(previous_state)

    features = torch.stack((candidate, retention[:, None].expand_as(candidate)), dim=-1)
    targets = torch.stack(states, dim=1).unsqueeze(-1)
    return features, targets


def make_examples(count, seed):
    generator = torch.Generator().manual_seed(seed)
    retention = 0.15 + 0.75 * torch.rand(count, generator=generator)
    level = 0.65 + 0.30 * torch.rand(count, generator=generator)
    jump_step = torch.randint(3, 7, (count,), generator=generator)
    return response_curves(retention, level, jump_step)


x_train, y_train = make_examples(192, seed=11)
x_test, y_test = make_examples(64, seed=12)
hidden_size = 16
gru = nn.GRU(input_size=2, hidden_size=hidden_size, batch_first=True)
regressor = nn.Linear(hidden_size, 1)
optimizer = torch.optim.Adam([*gru.parameters(), *regressor.parameters()], lr=0.02)
loss_fn = nn.MSELoss()


def predict_curve(sequences):
    states, _ = gru(sequences)
    return regressor(states)


gru.train()
regressor.train()
for _ in range(240):
    optimizer.zero_grad()
    loss = loss_fn(predict_curve(x_train), y_train)
    loss.backward()
    optimizer.step()

retention = torch.tensor([0.2, 0.8])
chart_x, chart_y = response_curves(retention, torch.tensor([0.8, 0.8]), torch.tensor([4, 4]))
gru.eval()
regressor.eval()
with torch.inference_mode():
    mae = (predict_curve(x_test) - y_test).abs().mean().item()
    print(f"整段狀態的測試 MAE {mae:.4f}")
    chart_predictions = predict_curve(chart_x)
    for row, value in enumerate(retention):
        print(f"保留比例 {value:.1f}，第 4 步實際 {chart_y[row, 4, 0]:.3f}，預測 {chart_predictions[row, 4, 0]:.3f}")
```

- `hidden_size` 可試 `8、16、32`。用整段 MAE 看總體誤差，再看跳變第一步，避免平穩的步數太多而蓋過轉折誤差。
- `lr` 太大時，曲線擬合可能在兩個解附近波動。可以將 `0.02` 與 `0.01` 放在相同驗證資料上比較，並確認訓練次數足夠。
- 要調整視窗長度時，修改 `steps` 的長度，同時檢查 `jump_step` 的上下界是否仍落在視窗內。此範例保留每一個時間步的輸出，而後續若只需要最後狀態，可改接最後一個時間步。
