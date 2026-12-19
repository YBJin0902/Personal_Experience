# 多層感知器（Multilayer Perceptron，MLP）

## 介紹

一筆用電資料可以整理成固定長度向量，例如時刻、氣溫與前一小時用電量。預測接下來的用電量時，可能需要同時看「天氣已夠熱」和「現在是否接近尖峰」。**多層感知器**（MLP）會用不同神經元將輸入組成新特徵，再讓下一層組合這些新特徵。

### 一個神經元到多個隱藏層

全連接層裡，每個神經元會拿到上一層的所有輸出。它為每個輸入設一個權重，將加權結果加起來，再加偏置。用 ReLU 時，算出 `-2` 會傳下去 0，算出 `3` 則會傳下去 3。因為權重不同，各神經元會在不同的輸入條件下有反應。後面的層能組合這些不同的反應，因此可以形成多段彎折的決策邊界。

### 資料如何改變網路

訓練先由輸入向前取得預測，再用標籤算出損失。反向傳播會求出各層參數應如何調整，最佳化器會依結果更新權重。預測新資料時，只做向前計算。最後一層要輸出數值或類別分數，由任務決定。 [scikit-learn 監督式神經網路說明](https://scikit-learn.org/stable/modules/neural_networks_supervised.html)

### 在 GIF 中看彎折的邊界怎麼出現

![同一批 XOR 樣本上，MLP 的藍橘預測區和黑色分界隨參數更新而改變](./intro.gif)

四團樣本落在四個角，同一條對角線屬於同一類。藍、橘底色是各位置的預測，黑線上的 B 類機率為 0.5。模型更新時，原本接近單條線的區域會逐步彎折，讓兩條對角線的點能被分開。動畫的準確率來自這批訓練點。後面的 Python 範例另用保留資料來比較泛化。

## 架構

圖中採用面板辨識程式的預設模型結構。Dropout 位於隱藏層之後，作用於訓練階段。 [面板辨識 MLP 原始碼](../../../RockChip_research/workspace/NPU/host-pc-model/MLP.py)

```mermaid
flowchart TD
    I["5 個色彩量測特徵"] --> N["Normalization"]
    N --> A["Dense 64 與 ReLU"]
    A --> D1["Dropout"]
    D1 --> B["Dense 64 與 ReLU"]
    B --> D2["Dropout"]
    D2 --> C["Dense 64 與 ReLU"]
    C --> D3["Dropout"]
    D3 --> O["Dense 10 與 Softmax"]
```

## 原理與說明

單層常寫成 $h=\phi(Wx+b)$。矩陣 $W$ 把所有輸入組合起來，偏置 $b$ 平移結果，啟用函數 $\phi$ 再產生非線性輸出。以 ReLU 為例，輸入 -2 會輸出 0，輸入 3 會輸出 3。各層訓練時透過反向傳播取得梯度，再由最佳化器更新權重。 [Keras Dense 層](https://keras.io/api/layers/core_layers/dense/)

全連接層的參數量為 `輸入數 × 輸出數 + 輸出數`。面板 MLP 的第一個 Dense 從 5 個特徵接到 64 個神經元，因此有 `5 × 64 + 64 = 384` 個可訓練參數。

## 非線性分類邊界如何形成

![兩種模型在 XOR 式四團樣本上的學習結果，左為邏輯斯迴歸，右為 MLP](./study-plot.png)

教學資料以四個角為中心，各自生成一群二維樣本。落在同一條對角線的兩群屬於同一類。深色線是模型預測 B 類機率為 0.5 的位置。左圖的邏輯斯迴歸只能形成一條直線邊界。右圖的兩層 MLP 隱藏層分別有 8 個神經元，學出可以分配四個角的彎折邊界。

### 追蹤張量與參數

同一批 60 筆二維資料送進右圖模型時，輸入形狀為 `60 × 2`。經第一層後變成 `60 × 8`，下一個隱藏層仍是 `60 × 8`，最後由單一二元分類分數轉為機率。第一個全連接層有 `2 × 8 + 8 = 24` 個參數。每個 ReLU 單元學出一個特徵組合，並在組合分數為正時輸出。後續各層將多個這樣的區域拼成更複雜的分界。

### 如何轉回面板量測問題

面板實作會把輸入從兩維換成五維，輸出從二元改成多個顏色類別。可以用不同層寬做比較，觀察較小模型是否能分辨常混淆的紅與橙。圖中的樣本點是訓練資料。要評估某個寬度是否足夠，還應看留出的量測批次和板端延遲。若訓練點附近的預測都很確定，但獨立批次的混淆矩陣仍有相鄰顏色互相誤判，可以回查亮度或色度的量測範圍是否改變。

## 應用實例與用法

### 用歷史負載與氣溫預測短期電力需求

Park 等人的電力負載研究用前饋神經網路，讓模型從氣溫和歷史負載等資訊學習短期的用電變化。這是固定長度向量的例子。可以把不同時間點的訊息放到固定欄位，再由 MLP 輸出一個預測負載。 [Park 等人的電力負載預測論文](https://robertmarks.org/REPRINTS/1991-05_ElectricLoadForecasting.pdf) · [分層感知器的短期負載研究](https://robertmarks.org/REPRINTS/1991_ShortTermElectric.pdf)

1. 每筆輸入可包含前一小時、前一天同時刻的負載，以及預測當下能取得的氣溫資訊。把待預測時刻的實測負載當成標籤。
2. 用一個線性迴歸或「沿用昨天同時刻」作為比較基準。在同一組較晚的日期測試 MLP，觀察它對尖峰時段的誤差是否改善。
3. 同時查看平均 MAE 和少數尖峰日的誤差。若模型常把尖峰估得太低，可回查訓練資料有多少相似的天氣與時段。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。用圖中相同的四個中心、離散程度和亂數種子產生 XOR 樣本，再用同一個訓練／測試切分比較邏輯斯迴歸與 MLP。

```python
import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, confusion_matrix
from sklearn.model_selection import train_test_split
from sklearn.neural_network import MLPClassifier

rng = np.random.default_rng(31)
centers = [(-1, -1), (-1, 1), (1, -1), (1, 1)]
features = np.vstack([rng.normal(center, 0.17, size=(15, 2)) for center in centers])
labels = np.repeat([0, 1, 1, 0], 15)
x_train, x_test, y_train, y_test = train_test_split(
    features, labels, test_size=0.25, stratify=labels, random_state=42
)

models = [
    ("邏輯斯迴歸", LogisticRegression()),
    ("MLP", MLPClassifier(
        hidden_layer_sizes=(8, 8), solver="lbfgs", max_iter=1200, random_state=29
    )),
]
for name, model in models:
    model.fit(x_train, y_train)
    predictions = model.predict(x_test)
    print(f"{name}，測試準確率 {accuracy_score(y_test, predictions):.3f}")
    print(confusion_matrix(y_test, predictions, labels=[0, 1]))
    print("四個中心的預測", model.predict(centers))
```

- `hidden_layer_sizes=(8, 8)` 指兩層各八個神經元。可以試 `(2,)`、`(8,)`、`(8, 8)`，用驗證資料觀察較小模型能否分開對角線上的群。
- `activation="relu"` 是這個範例使用的預設啟用方式。可比較 `"tanh"`，並用同一切分與種子來觀察成效。
- `alpha` 是權重正則化強度，越大越會壓低過大的權重。若模型出現收斂提醒，先看 `solver` 和 `max_iter`。這組小資料使用 `lbfgs`，可以先用相同設定比較架構。
