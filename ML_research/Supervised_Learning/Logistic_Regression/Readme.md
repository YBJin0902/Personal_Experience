# 邏輯斯迴歸（Logistic Regression）

## 介紹

以正常與瑕疵檢測為例，一筆樣本可以包含亮度和色度兩個數值，標籤是「正常 0」或「瑕疵 1」。**邏輯斯迴歸**從這些已知結果的樣本學出規則，對新量測輸出屬於正類的機率。此例的正類是瑕疵。

### 一筆輸入如何變成分類結果

1. **先算分數**。模型將特徵乘上各自權重，加上偏置，得到線性分數 $z$。特徵會一起決定分數的位置。
2. **再換成機率**。Sigmoid 把 $z$ 換成 0 到 1 之間的機率。$z=0$ 時為 0.5。$z$ 越大，機率越靠近 1。
3. **最後套門檻**。將機率與門檻比較。機率達到門檻便判為正類。

### 訓練會改變分數規則

若一筆的標籤是瑕疵，模型只給它 0.05 的正類機率，這筆預測的訓練損失會比給出 0.95 時更大。演算法根據所有訓練資料的損失調整權重與偏置。模型訓練好之後，仍可根據誤擋的代價和複查能力來選門檻。提高門檻通常會攔下較少樣本，實際漏判和誤報要從驗證集計算。 [Google 機器學習速成課程〈邏輯斯迴歸〉](https://developers.google.com/machine-learning/crash-course/logistic-regression)

### 在 GIF 中比較同一筆資料的門檻

![固定分數的樣本在 Sigmoid 曲線上得到約 0.78 的機率，水平門檻由 0.50 移到 0.90](./intro.gif)

星號從頭到尾代表同一筆資料，分數 $z=1.29$，正類機率約為 0.78。橘色線移到 0.50 或 0.65 時，星號在門檻上方。移到 0.80 或 0.90 時，星號在門檻下方。變動的是最後一個判定步驟。

## 架構

```mermaid
flowchart LR
    X["面板量測特徵"] --> S["線性分數 z"]
    S --> G["Sigmoid 函數"]
    G --> P["正類機率估計"]
    P --> T{"達到分類門檻"}
    T -->|是| B["標為瑕疵"]
    T -->|否| A["標為正常"]
```

機率估計和門檻判定是兩個步驟。調整門檻會改變最終類別，可直接使用既有的機率輸出重新判定。

## 原理與說明

二元模型的分數為 $z=w^\top x+b$。Sigmoid 把任意實數映射到 0 與 1 之間。

$$
p(y=1\mid x)=\frac{1}{1+e^{-z}}
$$

訓練用的是實際標籤與預測機率之間的交叉熵，通常還會加上正則化。從係數看模型時，某個特徵每增加一單位，正類的對數勝算會改變該特徵的係數值。若要處理互斥的多個類別，可對各類別分數套用 softmax，讓所有類別的機率加總為 1。 [scikit-learn 邏輯斯迴歸](https://scikit-learn.org/stable/modules/linear_model.html#logistic-regression)

若某片面板的 $z=1$，正類機率約為 0.73。用 0.5 當門檻會標為瑕疵。若流程要求機率至少 0.8 才攔截，同一筆會進入正常分支。

## 同一筆樣本如何跨過判定門檻

![左圖標出特徵平面上的兩個分類門檻，右圖顯示 Sigmoid、機率門檻與待判樣本](./study-plot.png)

左圖是兩項特徵的教學樣本散布，圓點表示正常，三角形表示瑕疵，底色越深代表模型越偏向其中一類。圖示模型指定 $z=x_1+0.8x_2-0.25$。深色實線對應機率 0.5，紫色虛線對應 0.8。兩條線取自同一個模型的等分數線。

- **0.50 門檻**。$p=0.5$ 對應 $z=0$，代入後得到 $x_1+0.8x_2-0.25=0$。
- **0.80 門檻**。將 Sigmoid 反解得到 $z=\log(0.8/0.2)\approx1.386$。斜率相同，高門檻線向瑕疵分數較高的一側移動。
- **星號樣本**。$(x_1,x_2)=(0.9,0.8)$，因此 $z=1.29$，右圖對應到 $p\approx0.78$。門檻用 0.50 時會標為瑕疵，用 0.80 時歸入正常。

### 把門檻連到實際檢測流程

門檻提高後，更多樣本會進到正常分支。對同一批資料降低門檻時，可以攔下更多真瑕疵，也可能多攔一些正常品。實際上可用驗證資料畫出門檻對應的漏判數、誤擋數與召回率，據此挑選符合複查人力的操作點。若機率本身會用來做風險分級，可再把預測機率分桶，例如觀察 0.7 到 0.8 的樣本中實際瑕疵占多少。

## 應用實例與用法

### 用乘客資料做 Titanic 生還分類

scikit-learn 的教學以 Titanic 乘客資料示範如何把不同型態的欄位送進邏輯斯迴歸。年齡與票價是數值欄位，性別、艙等與登船地點有類別意義。輸出是一位乘客的生還類別。這個案例適合練習資料清理與分類機率，歷史資料中的統計關係會受當時的乘客組成與救援條件影響。 [scikit-learn 的 Titanic 分類實例](https://scikit-learn.org/stable/auto_examples/compose/plot_column_transformer_mixed_types.html)

1. 用 `ColumnTransformer` 對數值欄做缺漏值處理及縮放，對類別欄做獨熱編碼。將轉換與模型放入同一個 `Pipeline`。
2. 以生還為正類時，可輸出正類機率和分類結果。先用驗證集比較不同門檻下的混淆矩陣，再依評估目標固定門檻。
3. 在測試資料核對假陽性及假陰性的數量。若要解讀各特徵的係數，可先確認類別欄位經編碼之後的名稱和基準。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。以下沿用圖中的正常與瑕疵樣本生成方式，以及待判點 `(0.9, 0.8)`。本例從訓練樣本學習權重，因此機率可能與圖中手動指定直線得到的 0.78 不同。

```python
import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import confusion_matrix, precision_score, recall_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

rng = np.random.default_rng(42)
normal = rng.normal((-1.0, -0.7), 0.58, size=(16, 2))
defective = rng.normal((0.95, 0.95), 0.63, size=(16, 2))
features = np.vstack((normal, defective))
labels = np.repeat([0, 1], 16)
x_train, x_test, y_train, y_test = train_test_split(
    features, labels, test_size=0.25, stratify=labels, random_state=42
)

model = make_pipeline(StandardScaler(), LogisticRegression(max_iter=500))
model.fit(x_train, y_train)
probabilities = model.predict_proba(x_test)[:, 1]
query_probability = model.predict_proba([[0.9, 0.8]])[0, 1]
print(f"待判樣本的瑕疵機率 {query_probability:.3f}")

for threshold in (0.50, 0.80, 0.95):
    predictions = (probabilities >= threshold).astype(int)
    precision = precision_score(y_test, predictions, zero_division=0)
    recall = recall_score(y_test, predictions, zero_division=0)
    query_label = "瑕疵" if query_probability >= threshold else "正常"
    print(f"門檻 {threshold:.2f}，待判樣本 {query_label}，精確率 {precision:.2f}，召回率 {recall:.2f}")
    print(confusion_matrix(y_test, predictions, labels=[0, 1]))
```

混淆矩陣的列是真實類別，欄是預測類別，順序均為正常、瑕疵。實例用同一組機率展示三個門檻的結果，其中前兩個與圖上相同。需要決定門檻時，在獨立的驗證資料選定，再用保留的測試資料報告一次結果。

- scikit-learn 1.10 起可用 `alpha` 控制正則化，`alpha` 越大，正則化越強。舊版可用等效的 `C=1/alpha`。可在驗證資料比較 `alpha=0.1、1、10`，觀察係數與召回率是否穩定。 [LogisticRegression 參數文件](https://scikit-learn.org/stable/modules/generated/sklearn.linear_model.LogisticRegression.html)
- 調分類門檻會改變預測類別，模型的機率輸出不變。依誤擋正常品與漏判瑕疵的代價選擇。
- `max_iter` 是優化器的迭代上限。遇到收斂提醒時，可確認特徵縮放，必要時再提高上限。
