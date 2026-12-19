# 隨機森林（Random Forest）

## 介紹

一棵決策樹能列出清楚的判斷規則，但一小部分訓練資料改變，有些節點選出的門檻就可能不同。**隨機森林**讓多棵決策樹各自從稍有差異的資料與特徵學習，再把這些樹的意見合在一起。

可以把訓練想成兩層抽樣。首先，每棵樹可以從訓練資料有放回抽取一份樣本。有些樣本會出現多次，有些只會被其他樹看到。其次，樹的每個節點只抽取部分欄位參加切割比較。因為看見的資料與候選特徵不同，各棵樹有機會學到不同的規則。

推論時，同一筆輸入會走遍各棵樹。分類可將各樹的類別機率取平均，選平均最高的類別。迴歸則取數值預測的平均。例如三棵樹給某類 0.9、0.6 與 0.3，合起來就是 0.6。增加樹數可能讓結果較穩定，也會增加儲存和推論成本，因此看預測表現時可以一起檢查模型大小。 [scikit-learn 隨機森林說明](https://scikit-learn.org/stable/modules/ensemble.html#random-forests-and-other-randomized-tree-ensembles)

## 架構

```mermaid
flowchart TD
    D["已標註製程資料"] --> A["抽樣 A"]
    D --> B["抽樣 B"]
    D --> C["抽樣 C"]
    A --> T1["決策樹 A"]
    B --> T2["決策樹 B"]
    C --> T3["決策樹 C"]
    Q["同一筆新量測"] --> T1 & T2 & T3
    T1 --> P["彙整各樹預測"]
    T2 --> P
    T3 --> P
    P --> O["輸出類別或連續值"]
```

## 原理與說明

每棵樹通常從訓練集中有放回地抽樣，同一筆資料有機會被抽中多次。訓練樹的節點時，從全部特徵中隨機選出候選子集合，再比較門檻。資料和特徵的兩種隨機性會降低樹與樹之間的相關性，讓平均過程較有機會抵銷個別決策的波動。

以 scikit-learn 的 `RandomForestClassifier` 為例，各樹輸出類別機率估計，森林對各類別取平均，再選最高分的類別。若三棵樹對瑕疵的機率估計分別是 0.8、0.7、0.3，平均為 0.6。迴歸時則平均各棵樹的數值預測。 [scikit-learn 隨機森林](https://scikit-learn.org/stable/modules/ensemble.html#random-forests-and-other-randomized-tree-ensembles)

## 看單棵樹和森林如何處理同一片樣本

![同一批非線性樣本在單棵樹與 60 棵樹下的分類邊界和機率底色](./study-plot.png)

左右使用相同的教學資料，樣本帶有少數翻轉的標籤。左邊是實際森林中的第一棵樹，右邊是 60 棵樹的平均。深色線是 B 類機率跨過 0.5 的位置。左圖一些窄小的區塊由單棵樹的切割造成。右圖的深淺顯示森林內的平均分數，靠近分界處可以看見較接近 0.5 的過渡區。

### 從三棵樹看平均方式

一筆資料經過不同樹時，可能到達類別比例不同的葉節點。

| 樹 | 葉節點中 B 類占比 |
| --- | ---: |
| 樹 1 | 0.80 |
| 樹 2 | 0.60 |
| 樹 3 | 0.20 |
| 平均 | 約 0.53 |

這筆資料的平均 B 類機率在 0.5 以上。即使兩個位置都被判為 B，落在深橘區的預測通常比分界附近更一致。各棵樹的錯誤仍可能相關，例如它們同時接觸到來自某一個帶有系統性誤差的量測批次。用不同批次評估有助於檢查這類問題。若要從輸出分數設定瑕疵攔截門檻，也應檢查機率與實測比例的對應。

## 應用實例與用法

### 用衛星光譜辨識土地覆蓋種類

M. Pal 的遙測研究用 Landsat-7 ETM+ 資料做土地覆蓋分類，並比較隨機森林與其他分類方法。對模型而言，一筆資料可以是一個標註像元及其光譜波段值。模型要從同一地點的多波段反射特性，判斷它屬於哪種地表覆蓋。 [Pal 的遙測隨機森林論文](https://doi.org/10.1080/01431160412331269698)

1. 用已標註的地表區域取得像元特徵，將不同波段對齊到一致座標，再準備固定的類別定義。
2. 用 `RandomForestClassifier` 擬合。可以比較樹數以及每次切割抽多少個候選波段，觀察不同地類的驗證召回率。
3. 若目標是分類新區域，可按地理區塊安排訓練與測試。鄰近像元容易帶有相似訊息，用整個保留區塊評估，較能看出模型換到其他位置的表現。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。用圖中的曲線和亂數種子產生兩類樣本，保留同樣的六筆翻轉標籤。訓練後比較第一棵樹和整座森林的機率，也在同一批保留資料上比較兩者。

```python
import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import balanced_accuracy_score
from sklearn.model_selection import train_test_split

rng = np.random.default_rng(21)
features = rng.uniform(-2.4, 2.4, size=(101, 2))
labels = (features[:, 1] > 0.45 * features[:, 0] ** 2 - 0.95).astype(int)
labels[[0, 8, 21, 44, 65, 87]] ^= 1
x_train, x_test, y_train, y_test = train_test_split(
    features, labels, test_size=0.25, stratify=labels, random_state=42
)

forest = RandomForestClassifier(
    n_estimators=60, max_depth=5, min_samples_leaf=3, random_state=42
).fit(x_train, y_train)
query = [[0.8, -0.50]]
for name, model in (("第一棵樹", forest.estimators_[0]), ("整座森林", forest)):
    predictions = model.predict(x_test)
    probability = model.predict_proba(query)[0, 1]
    score = balanced_accuracy_score(y_test, predictions)
    print(f"{name}，待判點 B 類機率 {probability:.3f}，測試平衡準確率 {score:.3f}")
```

- `n_estimators` 可試 `20、60、150`，用相同驗證切分觀察分數是否趨於穩定。樹越多也越需要儲存與推論資源。
- `max_depth` 和 `min_samples_leaf` 控制個別樹切割得多細。類別邊界附近有錯標時，較淺的樹或較大的葉節點可能降低局部波動。
- `max_features` 決定每次切割要抽取多少候選特徵。這個例子只有兩欄，可比較 `"sqrt"` 與 `None`，於驗證集觀察差異。
- 平衡準確率是各類召回率的平均。這個指標可以一起檢查兩類，避免樣本較多的一類主導分數。
