# K 最近鄰（K-Nearest Neighbors，KNN）

## 介紹

假設已在幾個房間做過 Wi-Fi 量測，知道每筆訊號強度向量和房間名稱。新資料只有訊號讀值，想由以往相似的量測推斷房間。**K 最近鄰**（KNN）會先找出與新資料最接近的 `k` 筆已知樣本，再讓這些樣本提供答案。

### 距離算的是哪裡相近

有兩個特徵時，可以將每筆資料畫成一個點。新樣本和舊樣本之間的歐氏距離，就是圖上的直線長度。Wi-Fi 例裡，點的座標是不同接收點的訊號強度，因此量到的是「訊號讀值相似到什麼程度」。如果資料的一欄以毫伏表示、另一欄範圍只在 0 到 1，毫伏欄的差值可能支配距離，就要決定是否先依訓練資料縮放。

### 擬合與預測各做什麼

擬合會保存訓練樣本與答案，並可建立近鄰查詢的索引。預測時依距離從小到大排序，再選前 `k` 筆。分類可以用等權投票或距離加權投票。若答案是連續值，例如兩個位置座標，可以平均鄰居的目標值。 [scikit-learn 最近鄰方法](https://scikit-learn.org/stable/modules/neighbors.html)

### 在 GIF 中看投票如何翻轉

![同一個待判點依序邀入 1、3、5、7 個鄰居，紫色圓表示最遠入選點的距離](./intro.gif)

星號固定在同一個位置。每次增加 `k`，紫圓會擴到最遠的入選樣本。當 `k=3` 時 A 有 2 票、B 有 1 票。放到 `k=7` 時，A 有 3 票、B 有 4 票，所以結果改為 B。選 `k` 時，可以用相同的驗證資料比較幾種鄰域大小，並回看分類翻轉的樣本是不是集中在兩群交界。

## 架構

```mermaid
flowchart TD
    X["訓練特徵與標籤"] --> S["建立訓練資料的縮放方式"]
    S --> L["已縮放的訓練樣本"]
    Q["一筆新的量測"] --> T["套用同一組縮放參數"]
    T --> D["計算與訓練樣本的距離"]
    L --> D
    D --> N["取最近的 k 筆"]
    N --> V["投票成類別或平均成數值"]
```

## 原理與說明

最常見的距離之一是歐氏距離。

$$
d(x,z)=\sqrt{\sum_{j=1}^{d}(x_j-z_j)^2}
$$

若同時使用亮度和色度，數值尺度較大的欄位可能支配距離。可用訓練集的平均與標準差標準化每欄，再對新資料套用同一組轉換。若某個欄位的尺度反映量測的重要度，則可在驗證時比較它的權重設定。`k` 小時容易受附近一筆異常值影響，`k` 大時會把更遠的樣本納入判斷。 [scikit-learn 最近鄰方法](https://scikit-learn.org/stable/modules/neighbors.html)

假設 `k=3`，而新量測的三個最近鄰分別為紅、紅、橙。使用等權投票就得到紅色。若採距離加權，極接近新量測的橙色樣本可能取得較大的權重。

## 比較 k 值如何改變投票

![同一組兩類樣本在 k 等於 3 與 7 時的分類底色、鄰域半徑與待判點](./study-plot.png)

星號是 $(2.35,2.42)$。實線是各自模型的分類邊界，底色表示把測試點放在該位置時得到的類別。紫色圓的半徑等於從星號到第 `k` 近鄰的距離，每條紫線連到這次參與投票的樣本。

| 名次 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 距離（約） | 0.308 | 0.310 | 0.335 | 0.760 | 0.875 | 1.164 | 1.306 |
| 鄰居類別 | B | A | A | B | A | B | B |

左圖 `k=3` 時，A 得 2 票、B 得 1 票。右圖 `k=7` 時，A 得 3 票、B 得 4 票，待判點因此換到 B 區。這說明鄰域擴大後，局部分布較密的類別可能和較大範圍的多數類別不同。若改用距離加權，前三個鄰居的影響會比距離超過 1 的鄰居大。

### 從資料尺度檢查結果

在相同的兩個樣本之間，若把特徵 2 乘以 100，歐氏距離會更受特徵 2 影響。做色彩辨識時，可先使用訓練資料擬合縮放，然後比較縮放前後的最近鄰清單，以及不同顏色在混淆矩陣中的變化。資料量上升時，除了選 `k` 的驗證結果，也要確認查詢時間和保存樣本所需的空間。

## 應用實例與用法

### RADAR 的室內無線訊號定位

Bahl 與 Padmanabhan 的 RADAR 研究先在室內已知位置建立訊號資料庫。定位時，系統用新一筆訊號強度向量搜尋訊號空間內的近鄰。論文也比較使用一個近鄰與平均數個近鄰位置的做法。這裡的「鄰近」是在訊號向量之間算出來的，最後的估計才回到實際平面座標。 [Microsoft Research 的 RADAR 論文](https://www.microsoft.com/en-us/research/publication/radar-an-in-building-rf-based-user-location-and-tracking-system/) · [論文全文](https://www.csd.uwo.ca/~hlutfiyy/Perv/Papers/Bahl2000_RADAR.pdf)

1. 在走廊或房間的參考點採集訊號，每筆記下各接收點的強度與實際位置。
2. 用保留的訊號量測搜尋 `k` 個近鄰，平均它們的 $(x,y)$ 作為定位結果。若只需要房間名稱，也可以對近鄰的房間標籤投票。
3. 用實際和估計位置之間的公尺誤差評估。可以按參考點、時間或量測輪次切分資料，觀察重複量測以外的定位情況。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。十個樣本和待判點就是圖上的座標。先用留一交叉驗證練習評估，再用全部十筆擬合，重現圖中兩種 `k` 對同一點的投票。

```python
import numpy as np
from sklearn.metrics import accuracy_score
from sklearn.model_selection import LeaveOneOut, cross_val_predict
from sklearn.neighbors import KNeighborsClassifier

features = np.array([
    [1.00, 1.00], [1.00, 2.20], [2.05, 2.50], [2.25, 2.10], [1.80, 3.10],
    [2.60, 2.60], [3.10, 2.30], [3.05, 3.35], [3.60, 2.80], [3.60, 3.70],
])
labels = np.repeat(["A", "B"], 5)
query = np.array([[2.35, 2.42]])

for k in (3, 7):
    model = KNeighborsClassifier(n_neighbors=k, weights="uniform")
    validation_predictions = cross_val_predict(model, features, labels, cv=LeaveOneOut())
    accuracy = accuracy_score(labels, validation_predictions)

    model.fit(features, labels)
    distances, indices = model.kneighbors(query)
    print(f"k={k}，留一準確率 {accuracy:.2f}，待判樣本分類 {model.predict(query)[0]}")
    for label, distance in zip(labels[indices[0]], distances[0]):
        print(f"  類別 {label}，距離 {distance:.3f}")
```

- `n_neighbors` 要小於或等於評估時每折的訓練筆數。較小的 `k` 反應局部樣本分布，較大的 `k` 會納入更遠的點。
- `weights="distance"` 會提高近鄰的影響，可先對照程式的距離列表，預判哪些票的權重會改變。
- 此圖兩軸使用同一示意尺度。真實特徵若量綱差異大，可組合 `StandardScaler` 與 KNN 成一條 `Pipeline`，在每個驗證切分內決定縮放，再比較距離及準確率。
