# 長短期記憶網路（Long Short-Term Memory，LSTM）

## 介紹

一段設備電流在開機時曾經出現較大的尖峰，過了一會每秒讀值都回到穩定區。若目前要判斷的狀態還取決於那次尖峰，模型需要把那段歷史留得夠久。**LSTM**（長短期記憶網路）讓循環網路學會在每一步保留、寫入或讀出多少記憶。

### 兩組狀態各做什麼

**細胞狀態** $c_t$ 是跨步保存的記錄。**隱藏狀態** $h_t$ 是當前這一步對後續層或下一時間步提供的表示。它們每一步都會更新。可以用以下三個動作理解更新順序。

1. **留舊值**。遺忘閘門 $f_t$ 乘上舊的細胞狀態，控制原本的記錄保留幾成。
2. **加新值**。輸入閘門 $i_t$ 控制候選內容 $g_t$ 有多少會寫入。把這份新內容加到保留的舊值，就得到新的 $c_t$。
3. **讀出狀態**。將新的 $c_t$ 轉換後，再由輸出閘門 $o_t$ 控制其中多少放進 $h_t$。

各閘門的比例由目前輸入和上一個隱藏狀態一起算，並隨訓練學得。因此真實序列中的閘門可以隨時間和維度改變。 [PyTorch 的 LSTM 與序列模型教學](https://docs.pytorch.org/tutorials/beginner/nlp/sequence_models_tutorial.html)

### 在 GIF 中單獨觀察遺忘閘門

![初始細胞狀態為 1，遺忘閘門固定在 0.9 或 0.5 時，記憶隨時間以不同速度衰減](./intro.gif)

把細胞狀態的某一維設為 1，先讓新寫入為 0。若每步都保留 0.9 倍，第 4 步剩 0.6561。若每步只保留 0.5 倍，第 4 步剩 0.0625。這兩條曲線說明：即使目前的量測暫時相同，先前資訊能影響多久，仍取決於模型在這幾步保留了多少。

## 架構

```mermaid
flowchart TD
    X["目前輸入與上一時刻的隱藏狀態"] --> F["遺忘閘門 f"]
    X --> I["輸入閘門 i 與候選值 g"]
    X --> O["輸出閘門 o"]
    C0["上一時刻細胞狀態 c"] --> K["逐元素乘上遺忘閘門"]
    F --> K
    I --> N["候選值乘上輸入閘門"]
    K --> C["相加形成新的細胞狀態"]
    N --> C
    C --> H["取 tanh 後乘上輸出閘門"]
    O --> H
    H --> Y["新的隱藏狀態"]
    C --> Z["細胞狀態傳到下一時間步"]
```

## 原理與說明

遺忘閘門 $f_t$、輸入閘門 $i_t$ 與輸出閘門 $o_t$ 都由目前輸入和上一個隱藏狀態計算，經 sigmoid 轉成 0 到 1 之間的權重。候選值 $g_t$ 通常經 tanh 轉換。符號 $\odot$ 代表逐元素相乘。

$$
c_t=f_t\odot c_{t-1}+i_t\odot g_t,\qquad
h_t=o_t\odot\tanh(c_t)
$$

例如只看其中一個維度，若原本細胞狀態是 0.6，遺忘閘門值是 0.9，輸入閘門值是 0.2，候選值是 0.4，則新的細胞狀態是 `0.9 × 0.6 + 0.2 × 0.4 = 0.62`。透過閘門與相加，細胞狀態能在適合的時間步保留先前記錄的資訊。 [PyTorch LSTM 公式](https://docs.pytorch.org/docs/2.16/generated/torch.nn.LSTM.html)

## 遺忘閘門如何控制記憶衰減

![細胞狀態從初值 1 開始，在固定遺忘閘門 0.9 與 0.5 下逐步衰減](./study-plot.png)

假設只觀察細胞狀態的一個維度，初始值 $c_0=1$。此例將輸入寫入項 $i_t g_t$ 設為 0，且在每個時間步固定同一個 $f$，因此更新式簡化為 $c_t=f^t$。兩條曲線表示在相同初值下，不同遺忘閘門會保留多少先前訊息。

| 遺忘閘門 | 第 1 步 | 第 4 步 | 第 8 步（約） |
| --- | ---: | ---: | ---: |
| 0.9 | 0.9 | 0.6561 | 0.4305 |
| 0.5 | 0.5 | 0.0625 | 0.0039 |

虛線標出第 4 步。藍線仍保留接近三分之二，橘線只剩十六分之一。在實際模型裡，每步會根據輸入和上一個隱藏狀態更新閘門值，每個維度也會有不同的閘門。若 $f_t$ 高且 $i_tg_t$ 同時偏大，就能保留舊值並加入新訊息。最後由 $o_t$ 控制這一步暴露給後續層的狀態量。

### 怎麼將不同時間尺度帶進設計

假設辨識一個異常要看開機後連續數十秒的升溫，先畫出該事件在多台機器上的實際時間分布，再比較合適的視窗。若將每秒一筆改為每 10 秒才取一筆，相同的 120 步會涵蓋不同的總時間，任務特徵也可能變掉。用相同的測試事件比較不同設定，分開看短暫尖峰與長時間升高的召回率。

## 應用實例與用法

### 從天氣雷達預測接下來的降雨

Shi 等人提出 ConvLSTM，使用前幾張雷達回波圖預測接下來的回波圖。它將 LSTM 內部的全連接變換改成卷積，使每個時間步保有二維空間結構。這樣既能沿時間累積雨帶的變化，也能用周圍格點的資訊估計鄰近位置的雨勢發展。 [Shi 等人的 ConvLSTM 降雨短時預測論文](https://papers.nips.cc/paper_files/paper/2015/file/07563a3fe3bbe7e3ba84431ad9d055af-Paper.pdf)

1. 教學實作可將多張連續雷達影像排成輸入序列，接在後面的實際影像就是預測目標。時間相近的窗格可依日期或降雨事件分組。
2. 若每一步輸出一張預測回波圖，可分時間距離查看位置偏差與強度偏差。也可以用設定的回波門檻，分開統計命中、漏報與誤報。
3. 這個案例的狀態是有空間維度的張量。下方的小型程式先用單一衰減數值練習「由前幾步預測下一步」，再把同樣的序列觀念延伸到影像。

## 可直接執行的 Python 範例

先安裝 `python -m pip install torch`，即可在 CPU 執行。沿用圖上的衰減公式 $c_t=c_0 f^t$。先從多個初始值與遺忘比例生成短曲線，讓 LSTM 從前四個觀測預測第五個。圖中的 $c_0=1$、$f=0.9$ 與 $f=0.5$ 各留作一個具體示例。

```python
import torch
from torch import nn

torch.manual_seed(42)
torch.set_num_threads(1)
lookback = 4


def decay_curves(initial, factor):
    steps = torch.arange(lookback + 1)
    return initial[:, None] * factor[:, None].pow(steps)


def make_examples(count, seed):
    generator = torch.Generator().manual_seed(seed)
    initial = 0.8 + 0.4 * torch.rand(count, generator=generator)
    factor = 0.45 + 0.50 * torch.rand(count, generator=generator)
    curves = decay_curves(initial, factor)
    return curves[:, :lookback, None], curves[:, lookback:]


x_train, y_train = make_examples(192, seed=11)
x_test, y_test = make_examples(64, seed=12)
hidden_size = 16
lstm = nn.LSTM(input_size=1, hidden_size=hidden_size, batch_first=True)
regressor = nn.Linear(hidden_size, 1)
optimizer = torch.optim.Adam([*lstm.parameters(), *regressor.parameters()], lr=0.02)
loss_fn = nn.MSELoss()


def predict_next(windows):
    _, (hidden, _) = lstm(windows)
    return regressor(hidden[-1])


lstm.train()
regressor.train()
for _ in range(220):
    optimizer.zero_grad()
    loss = loss_fn(predict_next(x_train), y_train)
    loss.backward()
    optimizer.step()

chart = decay_curves(torch.tensor([1.0, 1.0]), torch.tensor([0.9, 0.5]))
lstm.eval()
regressor.eval()
with torch.inference_mode():
    mae = (predict_next(x_test) - y_test).abs().mean().item()
    estimates = predict_next(chart[:, :lookback, None]).flatten()
    print(f"獨立測試 MAE {mae:.4f}")
    for factor, actual, estimate in zip((0.9, 0.5), chart[:, lookback], estimates):
        print(f"f={factor}，第 {lookback} 步目標 {actual:.4f}，預測 {estimate:.4f}")
```

圖中固定的 $f$ 是用來生成觀測序列的參數。範例只把前幾步的觀測值送給 LSTM，訓練時由模型自己學習如何使用內部閘門。

- `lookback` 設為 4 時，輸入是第 0 到 3 步，目標是第 4 步。調整它時，程式會同步改變生成長度和目標位置。
- `hidden_size` 決定隱藏狀態和細胞狀態的寬度，可比較 `8、16、32` 的驗證 MAE。
- `lr` 和迴圈次數一起決定訓練進度。比較設定時，用同樣的曲線範圍與獨立切分，分別查看快衰減與慢衰減的誤差。
