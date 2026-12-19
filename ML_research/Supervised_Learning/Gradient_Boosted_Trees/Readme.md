# 梯度提升樹（Gradient Boosted Trees，GBDT）

## 介紹

假設你在預測單車租借量。第一版先把所有時段預測成平均值，很容易在尖峰時段低估。此時可訓練一棵小樹，找出「哪些時段經常低估」以及需要補回多少。合併這次的修正後，再看還有哪些錯誤。**梯度提升樹**（GBDT）就是一輪一輪累積這種修正。

「提升」指的是每棵新樹接續目前的模型。「梯度」則來自訓練目標，告訴我們預測往哪個方向改，損失會變小。在使用平方誤差的迴歸裡，可以把修正方向理解成實際值與目前預測的差。在分類任務裡，修正的是和類別機率相關的模型分數。

每棵樹一般只負責一部分修正，整個模型把這些結果加起來。學習率決定每輪採用多少修正，樹的深度決定單棵樹能組合多少條件，提升輪數決定共加幾次。下方曲線把這個過程畫成第 0 輪的起始水平線，到後續逐步成形的預測曲線。 [scikit-learn 梯度提升樹說明](https://scikit-learn.org/stable/modules/ensemble.html#gradient-boosting)

## 架構

```mermaid
flowchart TD
    D["輸入特徵與真實目標"] --> F["先建立初始預測"]
    F --> R["計算目前損失的負梯度"]
    D --> R
    R --> T["擬合一棵淺樹"]
    T --> A["乘上學習率並加回目前預測"]
    A --> C{"還有提升輪次"}
    C -->|是| R
    C -->|否| O["保留完整的樹集成"]
```

## 原理與說明

梯度提升的每一輪會計算目前模型在每筆訓練資料上的損失對預測值的負梯度，再用新樹擬合其方向。使用平方誤差時，負梯度方向可用實測與預測之間的殘差理解。分類任務可以使用對數損失，樹所修正的是分類分數。

$$
F_m(x)=F_{m-1}(x)+\eta h_m(x)
$$

$F_m$ 是第 $m$ 輪之後的模型，$h_m$ 表示這一輪的樹修正，$\eta$ 是學習率。假設某筆資料目前預測為 70，新樹在該筆資料上輸出 8，而學習率為 0.25，更新後的預測會變成 72。推論時把初始預測和各輪樹的加權輸出合在一起。 [scikit-learn 梯度提升樹](https://scikit-learn.org/stable/modules/ensemble.html#gradient-boosting)

## 從預測曲線看每一輪修正

![左圖比較第 0、5、30、80 輪預測，右圖比較相同輪次的訓練與驗證 MAE](./study-plot.png)

圖中用一維製程特徵與合成目標做迴歸。左圖第 0 輪是把訓練目標的平均值套用到每筆資料，所以是水平線。第 5 輪開始看出一段較高的區域。第 30 與第 80 輪有更多階梯，每一級來自多棵淺樹疊加後在該區域產生的修正。

| 提升輪次 | 圖中驗證 MAE（約） |
| --- | ---: |
| 5 | 3.16 |
| 30 | 1.98 |
| 80 | 1.93 |

### 怎麼判讀訓練與驗證誤差

在這組合成資料裡，第 30 到 80 輪的訓練誤差繼續下降，驗證誤差改善較少。若用此圖挑輪數，可以用驗證曲線的低點或提早停止條件決定何時停止，最後再用另一批保留資料做測試。對製程資料，若不同批次的量測條件有漂移，按批次或時間切分更能反映實際的部署情境。

學習率調小時，每棵新樹的作用較弱，通常需要更多輪才能達到類似的擬合效果。樹的深度控制單棵樹一次可以表達多少條件組合。可用相同的驗證切分，一起比較學習率、深度與輪數。

## 應用實例與用法

### 從粒子碰撞事件中篩出訊號

Chen 與 He 在 Higgs Boson Machine Learning Challenge 的研究中，使用梯度提升樹區分模擬的 Higgs 訊號與背景事件。每筆輸入是一個碰撞事件的物理量測和衍生特徵，模型輸出事件的分類分數。論文也把物理上有意義的特徵加入模型，以改善訊號與背景的分離。 [Higgs Boson Discovery with Boosted Trees](https://proceedings.mlr.press/v42/chen14.html)

1. 若用公開資料做教學實作，先讓每列代表一個事件，準備訊號與背景標籤，並保留資料提供的事件權重。
2. 用驗證資料一起挑學習率、樹深與輪數。再由模型分數選擇信號候選事件的門檻。
3. 用題目定義的 AMS（近似中位顯著性）比較候選集合。這項指標會同時反映選中的訊號與背景，門檻的取捨可以直接對回研究目標。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。用圖中相同的資料生成函數和切分比較提升輪次。圖裡的保留資料在這裡用來選輪數，最後用另一組獨立生成的樣本測試。

```python
import numpy as np
from sklearn.ensemble import GradientBoostingRegressor
from sklearn.metrics import mean_absolute_error
from sklearn.model_selection import train_test_split


def true_target(feature):
    return 20 + 20 * feature + 12 * np.sin(5 * feature)


rng = np.random.default_rng(16)
feature = np.sort(rng.uniform(0, 1, size=95))
target = true_target(feature) + rng.normal(0, 1.7, size=feature.size)
x_train, x_val, y_train, y_val = train_test_split(
    feature.reshape(-1, 1), target, test_size=0.25, random_state=42
)

parameters = dict(max_depth=2, learning_rate=0.1, random_state=42)
trial = GradientBoostingRegressor(n_estimators=80, **parameters)
trial.fit(x_train, y_train)
validation_mae = [
    mean_absolute_error(y_val, prediction) for prediction in trial.staged_predict(x_val)
]
best_round = int(np.argmin(validation_mae)) + 1
for round_number in (5, 30, 80):
    print(f"第 {round_number} 輪，驗證 MAE {validation_mae[round_number - 1]:.2f}")
print("驗證 MAE 最低的輪數", best_round)

final_model = GradientBoostingRegressor(n_estimators=best_round, **parameters)
final_model.fit(feature.reshape(-1, 1), target)
test_rng = np.random.default_rng(24)
test_feature = test_rng.uniform(0, 1, size=30)
y_test = true_target(test_feature) + test_rng.normal(0, 1.7, size=test_feature.size)
predictions = final_model.predict(test_feature.reshape(-1, 1))
print(f"獨立測試 MAE {mean_absolute_error(y_test, predictions):.2f}")
print(f"特徵為 0.6 時的預測 {final_model.predict([[0.6]])[0]:.2f}")
```

- `learning_rate` 控制每棵樹要修正多少。若從 0.1 調到 0.05，可提高候選輪數上限，用驗證曲線重新選輪數。
- `max_depth` 控制單棵樹的變化幅度與切割數。以 `1、2、3` 比較訓練誤差和驗證誤差的落差。
- `n_estimators` 是提升輪數。程式先從驗證集決定它，再使用全部開發資料重訓，保留最後的測試資料做一次評估。
