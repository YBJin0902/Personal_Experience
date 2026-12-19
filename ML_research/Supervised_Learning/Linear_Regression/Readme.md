# 線性迴歸（Linear Regression）

## 介紹

假設你有一張租屋表，知道每間房子的坪數、屋齡和實際租金。新房源只有坪數和屋齡，想估計租金是多少，這就是**迴歸**問題，因為輸出是一個連續數值。已知的坪數和屋齡叫做特徵，實際租金是訓練時要對照的目標值。

**線性迴歸**把每個特徵乘上一個係數，再加上起始的基準值。若只用坪數，就能把模型畫成一條直線。加入屋齡時，可以想成用坪數與屋齡一起決定租金。若坪數的係數是每坪 400 元，在模型中屋齡相同的房源多一坪，預測就會增加 400 元。這個係數描述資料裡的預測關係。

訓練時，每筆樣本都有一個「實測減預測」的差，稱為**殘差**。最小平方法會找出讓殘差平方總和最小的係數。閱讀下一張散布圖時，可以把它想成同時調整直線的傾斜和位置，直到所有點到預測線的垂直誤差整體最小。 [Google 機器學習速成課程〈線性迴歸〉](https://developers.google.com/machine-learning/crash-course/linear-regression)

## 架構

```mermaid
flowchart LR
    I["驅動電流與溫度"] --> W["各特徵乘上係數"]
    W --> B["加總並加上截距"]
    B --> P["預測亮度"]
    P --> E["計算平方誤差"]
    Y["實測亮度"] --> E
    E -.-> W
```

虛線是訓練階段的誤差回饋。推論路徑從輸入開始，於預測亮度結束。

## 原理與說明

$$
\hat{y}=b+w_1x_1+\cdots+w_dx_d,\qquad
\min_{w,b}\sum_{i=1}^{n}(y_i-\hat y_i)^2
$$

`x` 是一筆量測的特徵，`w` 是係數向量，`b` 是截距。普通最小平方法選擇使殘差平方總和最小的係數。殘差是實測值減去預測值。平方會放大大誤差的影響，因此偶發的大誤差也可能明顯牽動擬合結果。高度相關的欄位則可能讓個別係數對資料變動敏感。 [scikit-learn 線性模型](https://scikit-learn.org/stable/modules/linear_model.html)

例如，假設量測範圍內擬合得到 `亮度 = 100 + 3 × 電流 − 2 × 溫度`，輸入 30 mA 與 25 °C，就得到 `100 + 90 − 50 = 140`。這些數字用於示範代入方式。

## 從散布圖看擬合線與殘差

![六筆 LED 模擬量測、最小平方法擬合線，以及 25 mA 樣本的垂直殘差](./study-plot.png)

圖中固定溫度，只看電流與亮度的關係。橘點是六筆教學用量測值，藍線是這六筆資料的最小平方法結果。沿著電流 25 mA 向上看，藍線落在約 83.10，橘點的實測值是 87，因此殘差是 `87 − 83.10 = +3.90`。正殘差表示模型在這一筆低估了亮度。

| 電流（mA） | 10 | 15 | 20 | 25 | 30 | 35 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 亮度（示意單位） | 46 | 61 | 70 | 87 | 92 | 107 |

### 怎麼從資料算出這條線

只有一項輸入時，斜率是特徵與目標離均差乘積的總和，除以特徵離均差平方的總和。截距可用 $\bar y-w\bar x$ 求得。這組資料擬合後得到 $\hat y=23.81+2.37x$，意思是在圖示條件下，電流每增加 1 mA，預測亮度約增加 2.37 單位。實際代入時可保留更多小數。

$$
w=\frac{\sum_i (x_i-\bar x)(y_i-\bar y)}{\sum_i(x_i-\bar x)^2}
$$

### 怎麼用殘差判斷模型是否合適

將每筆殘差畫在預測值或輸入電流的對應位置，並以零作水平基準。如果高電流端的殘差持續為負，表示模型在該區段常高估，可回看 LED 是否進入亮度飽和。如果殘差的散布隨電流變大，可以分電流區段報告 MAE。圖中樣本只涵蓋 10 到 35 mA，延伸到更高電流前可以先補量測點確認趨勢。

## 應用實例與用法

### 從環境量測估計電廠發電量

UCI 的 Combined Cycle Power Plant 資料集收錄複循環電廠在滿載運轉的每小時資料。輸入有環境溫度、氣壓、相對溼度與排氣真空度，目標是每小時的淨發電量，單位為 MW。可以用四欄輸入來建立線性迴歸基準，先掌握這些條件與發電量之間的整體關係。 [UCI 電廠發電量資料集](https://archive.ics.uci.edu/dataset/294/combined+cycle+power+plant)

1. 將四個感測欄位放入 `X`，發電量放入 `y`。用 `LinearRegression` 擬合訓練資料，再用留出的量測估計誤差。
2. 用 MAE 報告平均差多少 MW。將殘差對溫度作圖，檢查高溫與低溫區是否有不同的誤差方向。
3. 若手上有量測時間，可保留較晚的一段作驗證。資料只涵蓋滿載工況時，這個評估也對應滿載預測。

## 可直接執行的 Python 範例

安裝 `python -m pip install numpy scikit-learn` 後，將程式存成 `linear_regression.py` 執行。六筆電流與亮度就是圖上的橘點。圖中的擬合線使用全部六筆，這裡先保留 20 mA 和 30 mA 各一筆做測試，因此係數會略有不同。

```python
import numpy as np
from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_error

current_ma = np.array([10, 15, 20, 25, 30, 35], dtype=float).reshape(-1, 1)
brightness = np.array([46, 61, 70, 87, 92, 107], dtype=float)

train_rows = [0, 1, 3, 5]
test_rows = [2, 4]
model = LinearRegression(fit_intercept=True)
model.fit(current_ma[train_rows], brightness[train_rows])

predictions = model.predict(current_ma[test_rows])
print(f"斜率 {model.coef_[0]:.3f}，截距 {model.intercept_:.3f}")
for current, actual, predicted in zip(
    current_ma[test_rows, 0], brightness[test_rows], predictions
):
    print(f"{current:.0f} mA 實測 {actual:.1f}，預測 {predicted:.1f}，殘差 {actual - predicted:+.1f}")

print(f"測試 MAE {mean_absolute_error(brightness[test_rows], predictions):.3f}")
print(f"28 mA 的預測亮度 {model.predict([[28.0]])[0]:.1f}")
```

- `fit_intercept=True` 讓資料決定基準亮度。若先確認 0 mA 時的量測值應經過原點，可用 `False` 比較驗證殘差。
- `positive=True` 會限制係數為非負值。當輸入都有明確的單調關係時，可比較加入此限制後的誤差。若加入溫度且升溫可能降低亮度，這個限制就會影響模型表達負向關係。
- 本例只留下兩個測試點，MAE 用於練習如何計算。實際比較可保留整批量測，並按電流區間看誤差。
