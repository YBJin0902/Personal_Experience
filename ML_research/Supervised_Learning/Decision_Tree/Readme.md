# 決策樹（Decision Tree）

## 介紹

如果希望從振動和溫度判斷一台設備的狀態，可以先問「溫度是否超過某個門檻？」。低溫的資料可能直接得到正常，高溫的資料則再看振動。**決策樹**會把這種依序問問題的規則從訓練資料中學出來。

### 模型在一個節點學什麼

訓練資料每列都有特徵與標籤。樹從根節點開始，嘗試不同特徵和門檻，把資料分成兩群，例如「溫度不超過 0.60」和「超過 0.60」。選門檻時，可以評估分開以後各群的標籤是否比切割前更一致。若某個葉節點有 8 筆正常、2 筆異常，分類時可以輸出正常，並將 8/10 當成這個葉節點的正常比例。迴歸樹的葉節點可以輸出群內的目標平均。

### 一筆資料只走過它符合的分支

每個節點的條件只適用於抵達該節點的樣本。如果溫度偏低的分支已到達葉節點，模型就會在那裡產生結果。深度限制和葉節點最少樣本數可控制模型將資料切得多細。若葉節點總是只有一兩筆資料，多做幾次量測再看規則是否穩定，會比只看訓練準確率更有用。 [scikit-learn 決策樹說明](https://scikit-learn.org/stable/modules/tree.html)

### 在 GIF 中跟著星號走一次

![溫度先將資料水平切開，只有高溫那半部才依振動劃出垂直邊界](./intro.gif)

星號的溫度 0.83 高於 0.60，所以往高溫側。該區再看振動 0.78 是否高於 0.50，最後走到橘色的異常區。圖中的垂直線只畫在高溫側，對應樹上只有一個分支會檢查振動。

## 架構

```mermaid
flowchart TD
    A{"振動 RMS 大於 0.4 g"}
    A -->|否| N["正常"]
    A -->|是| T{"溫度大於 65 °C"}
    T -->|否| F["列為待複查"]
    T -->|是| E["判為異常"]
```

這是一棵示意樹。真實門檻由訓練資料決定，圖中的數值用來示範預測路徑。

## 原理與說明

訓練時，樹會比較候選特徵和門檻，優先採用能降低子節點加權不純度的分割。以分類的 Gini 不純度為例，$p_c$ 是節點中第 $c$ 類樣本占比。

$$
G=1-\sum_c p_c^2
$$

假設父節點有 8 筆正常與 2 筆異常，Gini 不純度是 0.32。若某候選門檻把資料分成「5 筆正常」與「3 筆正常加 2 筆異常」，兩邊的不純度分別是 0 與 0.48。加權後是 0.24，這次分割降低了 0.08。使用平方誤差準則的迴歸樹則可在葉節點輸出該節點的目標平均值。 [scikit-learn 決策樹](https://scikit-learn.org/stable/modules/tree.html)

## 把樹節點畫成平面上的切割線

![標準化振動及溫度的樣本網格和兩層決策樹的 L 形分類邊界](./study-plot.png)

用一組 10 × 10 的教學樣本網格擬合深度為 2 的分類樹。橫軸是振動，縱軸是溫度。樹先檢查溫度是否超過 0.60，再對高溫側檢查振動是否超過 0.50。背景標出模型在每個位置的預測，兩個條件同時成立的右上區域會判為異常。

| 範例 | 溫度 | 振動 | 路徑與結果 |
| --- | ---: | ---: | --- |
| A | 0.55 | 0.80 | 溫度未超過 0.60，走正常葉節點。 |
| B | 0.83 | 0.32 | 溫度超過 0.60，再測振動後走正常葉節點。 |
| C | 0.83 | 0.78 | 溫度和振動都超過門檻，走異常葉節點。 |

### 為什麼只畫了半條垂直黑線

振動條件只用在高溫分支，因此振動為 0.50 的黑線只在高溫區才分開兩類。圖中延伸到低溫側的灰色虛線只是讀座標的參考。解讀一棵樹時，沿著從根節點到葉節點的順序追蹤條件，再看每條切割線實際適用的範圍。若允許更多層，樹可以切出更多小區域。遇到只含極少樣本的葉節點時，可檢查該規則換到其他批次仍是否成立。

## 應用實例與用法

### 根據花朵量測辨識鳶尾花

scikit-learn 的官方範例用 Iris 資料的萼片、花瓣長度與寬度分類三種鳶尾花。它逐對選取特徵畫出二維分類區域，還畫出使用完整特徵的決策樹。花瓣較短時可能很快就走到一個單純的葉節點。相近的品種則會需要後續特徵與門檻進一步判斷。 [scikit-learn 的 Iris 決策樹範例](https://scikit-learn.org/stable/auto_examples/tree/plot_iris_dtc.html)

1. 先選兩欄特徵擬合淺樹，用二維圖對照每一條門檻線。再加入另外兩項量測，查看樹是否採用新的分割特徵。
2. 用保留資料比較不同深度的混淆矩陣。拿一筆量測逐節代入，確認每一個是否通過門檻的分支。
3. 檢查容易混淆的兩個品種。若只把二維圖中的兩欄交給模型，評估結果對應這兩欄的決策規則。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。用圖中的 10 × 10 座標生成振動與溫度樣本，並依圖示工況產生標籤。列出學到的規則後，可以把新量測代入，對照它走過的分支。

```python
import numpy as np
from sklearn.metrics import accuracy_score, confusion_matrix
from sklearn.model_selection import train_test_split
from sklearn.tree import DecisionTreeClassifier, export_text

levels = np.linspace(0.05, 0.95, 10)
vibration, temperature = np.meshgrid(levels, levels)
features = np.column_stack((vibration.ravel(), temperature.ravel()))
labels = ((features[:, 0] > 0.50) & (features[:, 1] > 0.60)).astype(int)
x_train, x_test, y_train, y_test = train_test_split(
    features, labels, test_size=0.25, stratify=labels, random_state=42
)

model = DecisionTreeClassifier(max_depth=2, min_samples_leaf=3, random_state=42)
model.fit(x_train, y_train)
print(export_text(model, feature_names=["振動", "溫度"]))
queries = [[0.80, 0.55], [0.32, 0.83], [0.78, 0.83]]
print("三筆新量測的預測", model.predict(queries))
predictions = model.predict(x_test)
print(f"測試準確率 {accuracy_score(y_test, predictions):.3f}")
print(confusion_matrix(y_test, predictions, labels=[0, 1]))
```

- `max_depth` 限制一條路徑能走多少個切割節點。試 `1、2、3`，用 `export_text` 核對新增的條件是否有意義。
- `min_samples_leaf` 避免切出樣本太少的葉節點。可試 `1、3、8`，看深度相同時是否仍會走到同一個瑕疵區。
- 標籤由座標門檻直接生成，測試結果反映模型是否學回這個規則。真實資料若有量測雜訊，可額外觀察門檻附近的誤判。
