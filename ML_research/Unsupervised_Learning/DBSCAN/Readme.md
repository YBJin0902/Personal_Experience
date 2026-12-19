# DBSCAN 密度分群

## 介紹

地圖上可能出現兩個沿不同道路延伸的店家群，還有零星的店。若只想根據點有多聚集把它們分組，**DBSCAN**會沿著相鄰的密集區擴張。它使用鄰域半徑 `eps` 和鄰域最少樣本數 `min_samples` 來界定「夠密」，由達到條件的區域形成群。

### 從一個圓分出三種點

| 種類 | 如何判定 | 在擴張中扮演的角色 |
| --- | --- | --- |
| 核心點 | 半徑 `eps` 的圓內有至少 `min_samples` 筆，包含自身。 | 可讓群繼續沿鄰近核心點擴張。 |
| 邊界點 | 自己的圓內不夠密，但落在核心點的鄰域。 | 可加入群集，擴張到這個點便停止。 |
| 雜訊點 | 完成群集擴張後仍未納入任何一群。 | 維持雜訊標記，留待檢查。 |

群可以沿著一串核心點形成彎曲的形狀，即使兩端相距很遠，仍可能連在同一群。若半徑變大，兩個鄰近的密集區可能接合。若半徑太小，稀疏的一群也可能無法形成。 [DBSCAN 原始論文](https://cdn.aaai.org/KDD/1996/KDD96-037.pdf) · [scikit-learn DBSCAN 說明](https://scikit-learn.org/stable/modules/clustering.html#dbscan)

### 在 GIF 中沿核心點把一群找出來

![以原點的虛線圓判斷核心點，沿左群核心擴張，再標出邊界和雜訊](./intro.gif)

在 `eps=0.34`、`min_samples=4` 的示意圖中，原點的圓內有 6 筆，因此能當作擴張起點。之後檢查相鄰點的鄰域，把左群含有的核心與邊界點依序標出。最後留下的叉號，在這次半徑與密度設定下都找不到可將其納入的核心群。

## 架構

```mermaid
flowchart TD
    X["一筆尚未走訪的樣本"] --> N["找 eps 距離內的鄰居"]
    N --> K{"鄰域樣本達到 min_samples"}
    K -->|是| C["核心點，可開始擴張群集"]
    C --> E["沿能到達的核心點繼續擴張"]
    E --> B["納入毗鄰核心的邊界點"]
    K -->|否| U["暫時未歸群，仍可能是邊界點"]
    U --> O["完成擴張後保留未歸群點為雜訊"]
```

## 原理與說明

- **核心點**的 `eps` 鄰域內至少有 `min_samples` 筆樣本，樣本本身也計入。
- **邊界點**鄰近某個核心點，但自己的鄰域密度未達核心條件。它可以進入群集。
- **雜訊點**在整個分群完成後仍未納入群集。scikit-learn 以標籤 `-1` 表示。

假設一維資料為 `0、0.1、0.2、0.3、1.0`，`eps=0.15`，`min_samples=3`。0.1、0.2 的鄰域分別有三筆樣本，兩者是核心點。0 和 0.3 各接近一個核心點，成為同群的邊界點。1.0 附近沒有其他樣本，會被留為雜訊。 [scikit-learn DBSCAN](https://scikit-learn.org/stable/modules/clustering.html#dbscan)

## 用鄰域圓讀懂核心點、邊界點與雜訊

![DBSCAN 散布圖，圓點是核心點、空心三角形是邊界點、叉號是雜訊](./study-plot.png)

左群以 $(0,0)$ 為示例，藍色虛線圓半徑是 0.34。圖中設定 `min_samples=4`。圓內有中心本身和周圍五個樣本，所以這個點是核心點。距離的單位來自兩個輸入特徵的尺度。

- **左側空心三角形**位於 `(-0.54, 0)`，與 `(-0.24, 0)` 的核心點相距 0.30。因此它能加入左群。它自己鄰域內的樣本數仍低於 4。
- **靠上方的叉號**位於約 `(0.72, 0.89)`。附近沒有能把它納入群集的核心點，最後標為雜訊。
- **群集擴張**會沿相鄰核心點繼續。左群兩側的邊界點雖然在圓外，仍然可能鄰近左群內的另一個核心點。

### 怎麼用近鄰距離檢查 eps

先固定 `min_samples`，對每個樣本計算達到這個鄰域樣本數所需的半徑。使用包含樣本自身的約定時，這是距離表中的第 `min_samples` 個值，第一個值為 0。將各樣本的半徑從小到大排列，觀察曲線在哪個位置從密集區開始陡升，再試附近的 `eps`。同時看群數、核心點以及雜訊比例。把 `eps` 調過大可能接合原本分開的群，調過小則可能使一個稀疏區域分裂。

## 應用實例與用法

### 找出地理點群與分散點

Ester 等人在提出 DBSCAN 的論文中，同時使用了合成空間點和 SEQUOIA 2000 地理資料。作者藉由這些資料觀察群集可以如何沿點間的連接形成，以及零散的點如何留為雜訊。每個空間資料集的群數會由給定的密度條件和點的位置決定。 [Ester 等人的 DBSCAN 實驗](https://cdn.aaai.org/KDD/1996/KDD96-037.pdf)

1. 如果用在自己的地圖點，先把座標轉成適合量測距離的座標系。例如平面投影的座標採公尺時，`eps=100` 表示約一百公尺的鄰域。
2. 對相同資料試幾個鄰域半徑，把核心點、邊界點和雜訊畫在底圖上。比較群集邊界是否沿商街、園區或道路分布。
3. 回查地圖與原始紀錄。偏遠但真實的地點也可能被標為雜訊，這可以作為後續人工檢查的線索。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。使用圖中的兩群樣本和周圍雜訊，設定 `eps=0.34` 與 `min_samples=4`。DBSCAN 會對這批點分群。程式也示範拿新點和既有核心點比距離，判斷它是否落在其中一個群的鄰域。

```python
import numpy as np
from sklearn.cluster import DBSCAN
from sklearn.metrics import silhouette_score

features = np.array([
    [0, 0], [-0.24, 0], [0.24, 0], [0, 0.22], [0, -0.22], [-0.15, 0.15],
    [-0.54, 0], [0.53, 0], [1.43, 0.39], [1.65, 0.40], [1.87, 0.40],
    [1.65, 0.62], [1.65, 0.18], [1.81, 0.56], [2.16, 0.39],
    [0.72, 0.89], [-0.67, 0.81], [1.03, -0.65], [2.30, -0.36],
])
model = DBSCAN(eps=0.34, min_samples=4)
labels = model.fit_predict(features)
assigned = labels >= 0
group_count = len(np.unique(labels[assigned]))
print("分群標籤", labels)
print("核心點索引", model.core_sample_indices_)
print(f"群數 {group_count}，雜訊占比 {(~assigned).mean():.1%}")
if 1 < group_count < assigned.sum():
    score = silhouette_score(features[assigned], labels[assigned])
    print(f"已歸群樣本的輪廓係數 {score:.3f}")

query = np.array([0.05, 0.05])
distances = np.linalg.norm(model.components_ - query, axis=1)
nearby_labels = labels[model.core_sample_indices_[distances <= model.eps]]
candidates = np.unique(nearby_labels)
if len(candidates) == 1:
    print("待判樣本可附到群", candidates[0])
elif len(candidates) > 1:
    print("待判樣本鄰近多個群", candidates)
else:
    print("待判樣本位於既有核心點的鄰域外")
```

- `eps` 使用圖中的座標單位。可先比較 `0.25、0.34、0.45`，觀察群數、各群成員與雜訊比例怎麼變。
- `min_samples` 包含樣本本身。增大這個值會要求核心點附近有更多鄰居。在不同密度的量測區重跑，查看是否有整群被歸到雜訊。
- scikit-learn 的 DBSCAN 提供 `fit_predict`。程式最後的鄰域檢查固定住既有核心點，適合核對一筆新資料接近哪些群。若要判斷新資料是否形成新群，需把它們和待分析的資料重新做分群。 [scikit-learn DBSCAN](https://scikit-learn.org/stable/modules/clustering.html#dbscan)
