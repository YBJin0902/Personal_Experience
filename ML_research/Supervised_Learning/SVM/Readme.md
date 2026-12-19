# 支援向量機（Support Vector Machine，SVM）

## 介紹

先想像一張散布圖上有兩團點，一團是正常運轉，另一團是異常。若有好幾條線都能分開它們，**支援向量機**（SVM）會優先找一條讓兩側留有較寬空間的分隔線。這道空間叫**間隔**，直覺上是邊界移動少許時，越不容易立刻跨到一筆訓練資料。

### 決策邊界、間隔和支援向量

- **決策邊界**是分數 $f(x)=0$ 的地方。新樣本落在兩側時，決策分數有不同的正負號。
- **間隔線**是同一線性模型的 $f(x)=+1$ 和 $f(x)=-1$。它們標出邊界兩側的間隔，實際距離取決於權重的大小。
- **支援向量**是對決定邊界有貢獻的訓練樣本。在圖中兩類清楚分隔的例子裡，它們位在間隔線上。可重疊的資料也可能有點落入間隔內。

### 訓練怎麼處理重疊

「讓間隔變寬」與「讓更多訓練點遵守間隔」可能需要取捨。`C` 是對違反間隔的懲罰強度。若直線形狀不足以表達分隔，可以用 RBF 等核函數，依輸入之間的相似關係建立彎曲邊界。 [scikit-learn SVM 說明](https://scikit-learn.org/stable/modules/svm.html)

### 在 GIF 中依序找出三個位置

![先畫兩類資料，再加上決策中線、正負間隔線，最後圈出支援向量](./intro.gif)

動畫用同一個已訓練的模型逐層標示。先找到實線兩側的預測類別，再看虛線哪裡經過資料點。最後圈起的兩個樣本可以和後面 Python 輸出的支援向量座標核對。

## 架構

```mermaid
flowchart TD
    X["已標註的感測特徵"] --> S["標準化特徵"]
    S --> M["依核函數與 C 擬合分類邊界"]
    M --> V["保留支援向量及其係數"]
    Q["新量測套用同一組標準化"] --> F["計算決策分數"]
    V --> F
    F --> O["輸出狀態類別"]
```

## 原理與說明

線性 SVM 的邊界為 $w^\top x+b=0$。在二元分類時，可以從決策分數的正負判斷輸入落在邊界哪一側。實際資料通常有些重疊，因此軟間隔 SVM 允許部分訓練樣本違反間隔，並用 `C` 控制這些違反情形的懲罰。`C` 較大時，模型會更重視減少這類違反。

核函數可用來建立非線性邊界。RBF 核讓距離較近的點具有較高的相似度，`gamma` 控制相似度隨距離降低的速度。

$$
K(x,z)=e^{-\gamma\lVert x-z\rVert^2}
$$

若兩點距離平方為 2，且 $\gamma=0.5$，兩點的核值為 $e^{-1}\approx0.37$。當 $\gamma$ 增大時，模型中的每個支援向量影響較局部的範圍。 [scikit-learn 支援向量機](https://scikit-learn.org/stable/modules/svm.html)

## 看得見的分類邊界與間隔

![線性 SVM 的樣本、f(x) 等於 0 的邊界、正負間隔線與圈起來的支援向量](./study-plot.png)

深色實線是 $f(x)=0$，藍、橘兩條虛線分別是 $f(x)=-1$ 和 $f(x)=1$。紫圈標出這組資料的支援向量，各落在一側的間隔線上。判斷一筆新量測時，先看它落在實線哪一側。在圖示模型中橘側的 $f(x)>0$，對應類別 B。

### 分數和實際幾何間隔

線性模型的 $f(x)=w^\top x+b$ 是決策分數。若要換成特徵平面上到邊界的帶正負距離，則是 $f(x)/\lVert w\rVert$，兩條虛線之間的距離是 $2/\lVert w\rVert$。圖中的間隔寬約為 1.49 個特徵座標單位。若將虛線上的樣本往中心移近一點，重新訓練時可能會改變邊界的位置。

### 有重疊的樣本怎麼辦

實際量測常有重疊或誤標，軟間隔會容許樣本落入間隔，甚至出現在邊界另一側。可畫同一批樣本並分別擬合不同 `C`，觀察邊界為了容納訓練樣本而變動的程度。換成 RBF 時，`gamma` 決定相似度衰減速度。只看訓練散布圖容易偏好過度貼著樣本的邊界，因此需一起比較保留批次上的誤報和漏報。

## 應用實例與用法

### 辨識郵件上的手寫數字

Cortes 與 Vapnik 在 SVM 論文中，用美國郵政資料庫的 `16 × 16` 手寫數字影像做實驗。每張圖被表示為像素資料，輸出是 0 到 9 的數字類別。論文比較不同次數的多項式核，也說明二元分隔方法如何組合成多類識別。 [Cortes 與 Vapnik 的原始論文](https://homepages.math.uic.edu/~lreyzin/papers/cortes95.pdf)

1. 在教學實作中，可將對齊、縮放後的影像攤平成一列像素，加入同一個資料前處理流程，讓訓練與預測使用相同表示。
2. 用線性模型建立基準，再比較 RBF 或多項式核。用驗證資料調整 `C` 和核參數，特別檢查相似筆跡是否還能分開。
3. 在保留資料查看混淆矩陣，例如哪些「3」被誤判為「8」。若有書寫者識別資訊，可按書寫者分組評估，檢查模型遇到新筆跡時的表現。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。程式用分界圖的十個座標以及線性 SVM。留一交叉驗證讓每筆資料都在未參與該輪訓練的情況下被預測。最後在完整資料上重新擬合，可以列出圖裡被圈起的支援向量。

```python
import numpy as np
from sklearn.metrics import accuracy_score
from sklearn.model_selection import LeaveOneOut, cross_val_predict
from sklearn.svm import SVC

features = np.array([
    [0.70, 0.80], [1.40, 1.20], [2.15, 1.65], [1.65, 2.25], [2.40, 0.90],
    [3.45, 2.55], [2.75, 3.25], [4.10, 3.10], [3.50, 3.75], [4.35, 2.40],
])
labels = np.repeat(["A", "B"], 5)
model = SVC(kernel="linear", C=10)
validation_predictions = cross_val_predict(model, features, labels, cv=LeaveOneOut())
print(f"留一準確率 {accuracy_score(labels, validation_predictions):.2f}")

model.fit(features, labels)
query = [[2.8, 2.7]]
decision_score = model.decision_function(query)[0]
margin_width = 2.0 / np.linalg.norm(model.coef_[0])
print("支援向量", model.support_vectors_)
print(f"兩條間隔線的距離 {margin_width:.3f}")
print(f"待判樣本 {model.predict(query)[0]}，決策分數 {decision_score:+.3f}")
```

- `C` 控制違反間隔的懲罰。在類別有重疊的資料上，可比較 `0.1、1、10` 對驗證表現和支援向量數的影響。
- `kernel="rbf"` 可建立彎曲的邊界。此時可以用 `gamma="scale"` 當起點，與 `C` 一起調。換核後仍可讀 `decision_function`，上面依線性權重算間隔寬度的公式適用於線性模型。
- 這組教學座標的兩軸尺度接近。真實感測資料若尺度不同，可用含 `StandardScaler` 的 `Pipeline` 在各訓練切分內估計縮放參數。
