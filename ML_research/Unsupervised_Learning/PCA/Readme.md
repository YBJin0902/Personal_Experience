# 主成分分析（Principal Component Analysis，PCA）

## 介紹

如果氣溫感測器 A 與 B 總是一起升高、一起降低，兩欄的數值雖然不同，卻有一大部分變化是共同的。**PCA**（主成分分析）會找出能描述共同變化的方向，再依需要只保留較重要的幾個方向。得到的特徵是新的座標，每個新欄位都可能由多個舊欄位組成。

### 先置中，再選方向

先從每筆資料減去訓練資料的平均，所以所有方向都通過點群的中心。對任一方向，把每個點垂直投影上去，就能用一條軸上的刻度表示原本的點。PCA 會找投影後分散程度最大的方向，稱為 **PC1**。再從和它垂直的方向中找剩餘變異最大的 **PC2**，後續以此類推。

### 保留一個方向會留下什麼

若只保留 PC1，就只記下每個點沿 PC1 的帶正負座標。用這個數字還原回原平面時，會回到 PC1 上的投影點。原點與投影點的距離就是這次降維造成的幾何重建誤差。解釋變異比例表示沿這個方向保留了多少原本的總變異。特徵的單位若差很多，是否標準化會改變主方向。 [scikit-learn PCA 說明](https://scikit-learn.org/stable/modules/generated/sklearn.decomposition.PCA.html)

### 在 GIF 中轉動投影方向

![比較水平、垂直、斜向與 PC1 的投影，觀察投影點沿線分開的程度](./intro.gif)

藍色是原本的樣本，空心點是每個點往橘線投影的位置。前面幾格試不同角度，底部會顯示該方向保留的變異。最後一格用 PCA 找出的方向，約保留 98.4% 的變異。若目的還包括辨識小量異常，可以在不同成分數下比較下游任務的驗證指標。

## 架構

```mermaid
flowchart LR
    X["多欄感測特徵"] --> C["以訓練資料平均值置中"]
    C --> S["尋找依變異大小排序的主成分"]
    S --> K["保留前 k 個方向"]
    K --> P["將資料投影到保留方向"]
    P --> Z["輸出 k 維座標"]
```

## 原理與說明

若 $W_k$ 各欄是保留的主成分方向，$\mu$ 是訓練資料平均，則單筆資料的新座標為 $z=W_k^\top(x-\mu)$。可透過對置中矩陣做奇異值分解來求這些方向。每個成分的解釋變異比率表示該方向保留了多少總變異。scikit-learn 的 `PCA` 會置中資料，特徵縮放可在前處理階段視用途加入。 [scikit-learn PCA](https://scikit-learn.org/stable/modules/generated/sklearn.decomposition.PCA.html)

例如有四筆二維資料 `(-2,-2)、(-1,-1)、(1,1)、(2,2)`。所有點都在 `y=x` 的方向上，第一主成分可取 $(1,1)/\sqrt{2}$。把 $(2,2)$ 投影到該方向，得到一維座標 $2\sqrt{2}$。垂直方向沒有資料變異，在此例保留一個成分就能表達全部點的位置。

## 從座標軸轉向理解降維

![二維散布、通過資料平均的 PC1 與 PC2，以及一筆樣本垂直投影到 PC1](./study-plot.png)

橘線 PC1 沿點群拉長的方向，紫線 PC2 與它垂直。兩條線交於訓練資料平均 $(\bar x_1,\bar x_2)$。圖中的虛線從 $(1.2,1.55)$ 指到橘線上的投影點。若保留一個成分，這筆樣本只儲存在 PC1 上的帶正負座標。圖示中的投影點約是原座標系的 $(1.42,1.28)$，可視為由一維座標重建回來的近似位置。

### 解釋變異與重建誤差

這組教學資料約有 98.4% 的總變異落在 PC1，另外約 1.6% 落在 PC2。只保留 PC1 時，樣本被沿垂直方向拉回橘線，這條虛線的長度就是該筆的幾何重建誤差。在這個二維例子中，保留兩個主成分就能完整重建原始點。

### 換到真實資料時看哪幾項

先用成分權重查看哪個原始欄位主導 PC1、PC2，並對照原量測單位。若亮度的數值範圍遠大於色度，使用標準化前後可能得到不同的主方向。如果用 PCA 做分類前處理，可以同時看累積解釋變異與下游模型的驗證結果。例如瑕疵訊號只出現在少量樣本，可能落在整體變異較小卻與瑕疵辨識相關的方向。

## 應用實例與用法

### 在少量座標中表達人臉影像

Turk 與 Pentland 的 Eigenfaces 研究將大小對齊的人臉灰階影像攤成像素向量，從訓練照片找出影像變異的主要方向。每個方向重新排成影像後，呈現一種常見的整體明暗與外型變化。新照片可先減去平均臉，再投影成一組係數，然後在較低維的座標空間比較相似度。 [Turk 與 Pentland 的 Eigenfaces 論文](https://www.cs.utexas.edu/~grauman/courses/spring2007/395T/papers/turk_pentland_1991.pdf)

1. 用尺寸、對齊方式一致的訓練影像估計平均與成分。將同一張保留圖以 5、20 或更多成分重建，觀察原圖中哪些細節逐步回來。
2. 用保留影像的重建誤差比較成分數。若低維向量還要供下游分類使用，可同時評估分類結果。
3. 注意排序依據是影像的總變異。光源方向如果主導訓練影像的差異，前面的成分也可能主要反映光照。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。使用散布圖的 11 筆座標。先保留其中三筆，再用其餘資料學投影方向。降維效果用解釋變異與保留資料的重建誤差來觀察。

```python
import numpy as np
from sklearn.decomposition import PCA
from sklearn.metrics import mean_squared_error
from sklearn.model_selection import train_test_split

features = np.array([
    [-2.50, -1.90], [-2.10, -1.50], [-1.70, -0.90], [-0.80, -0.90],
    [-0.50, 0.20], [0.20, 0.05], [0.50, 0.70], [0.90, 0.45],
    [1.20, 1.55], [1.90, 1.25], [2.35, 2.20],
])
x_train, x_test = train_test_split(features, test_size=3, random_state=42)
query = [[1.20, 1.55]]

for k in (1, 2):
    model = PCA(n_components=k).fit(x_train)
    projected = model.transform(x_test)
    reconstructed = model.inverse_transform(projected)
    query_coordinates = model.transform(query)
    print(f"保留 {k} 維，解釋變異 {model.explained_variance_ratio_.sum():.2%}")
    print("圖中指定點的主成分座標", query_coordinates.round(3))
    print("指定點投影後的原座標", model.inverse_transform(query_coordinates).round(3))
    print(f"測試重建 MSE {mean_squared_error(x_test, reconstructed):.4f}")
```

- `n_components` 可用固定的維度，也可在適用的求解方式下指定要保留的變異比例，例如 `PCA(n_components=0.95, svd_solver="full")`。
- PCA 內部會依訓練資料的平均置中。當欄位的尺度差很多，可比較先標準化與保留原單位的成分結果。如果用 PCA 做分類前處理，將縮放和 PCA 放進訓練用 `Pipeline`。
- 主成分方向的正負號可能隨訓練切分改變。用還原後的原座標和重建誤差對照圖比較容易。
