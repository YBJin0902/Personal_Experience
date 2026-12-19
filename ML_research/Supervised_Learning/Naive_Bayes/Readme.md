# 樸素貝氏（Naive Bayes）

## 介紹

若要將文章分成財經與體育，訓練資料是一批已知道主題的文章。每筆文章可以用詞頻向量來表示，答案是主題。**樸素貝氏**會分別估計兩件事：各主題在資料中有多常見，以及在特定主題下看到某個詞有多常見。

### 用原本的比例和新線索一起計分

一開始，如果一半文章是財經、一半是體育，兩個主題的**先驗**都為 0.5。當新文章出現「股價」，模型會查看這個詞在財經與體育文章各有多常見，並調整兩邊的分數。看到更多詞時，同樣的資訊會繼續累計。最後把各類分數正規化，就得到模型估計的**後驗機率**。

「樸素」指已給定類別時，模型將特徵當成可以分開處理的線索。一篇同時出現「公司」和「經營」的文章，兩個詞會分別影響分數。若兩個詞幾乎總是一起出現，這種做法可能給重複訊息較大影響。文字詞頻可用多項式樸素貝氏，溫度、振動等連續量測則可用高斯樸素貝氏。 [scikit-learn 樸素貝氏說明](https://scikit-learn.org/stable/modules/naive_bayes.html)

### 在 GIF 中看新的證據如何改變排名

![從同樣先驗開始，依序乘入溫度與振動的條件密度，再得到 A 與 B 的後驗機率](./intro.gif)

兩類起始都是 0.5。先乘上溫度條件密度後，A 的分數是 0.30、B 是 0.15。加入振動後，A 變成 0.060、B 變成 0.075，排名便反轉。最後用兩者總和 0.135 正規化，得到約 0.444 和 0.556。這個例子採乘法方便讀圖，程式可以改用對數相加避免許多小值相乘後下溢。

## 架構

```mermaid
flowchart LR
    A["已標註的訓練資料"] --> P["估計各類別的先驗機率"]
    A --> F["估計各類別的特徵分布"]
    N["新資料的特徵"] --> S["計算每個類別的分數"]
    P --> S
    F --> S
    S --> C["選最高分的類別"]
```

## 原理與說明

對每個候選類別 $c$，把它的先驗機率與每項特徵的條件機率相乘。實作通常改用對數相加，降低很多個小機率相乘時的數值下溢風險。

$$
\operatorname{score}(c)=\log P(c)+\sum_j \log P(x_j\mid c)
$$

| 常用變體 | 特徵形式 | 例子 |
| --- | --- | --- |
| Gaussian Naive Bayes | 連續值，以各類別的平均與變異描述每個特徵。 | 用溫度與振動值分辨兩種常見運轉狀態。 |
| Bernoulli Naive Bayes | 二元值，記錄某個特徵是否出現。 | 根據報修文字是否含某些詞判斷類別。 |
| Multinomial Naive Bayes | 非負的詞頻或計數。 | 使用郵件各詞的出現次數做垃圾郵件分類。 |

Multinomial 模型會按詞的出現次數累加對數機率。若「促銷」出現兩次，該詞的對數機率就在該類別分數中加兩次。可加入平滑參數 `alpha`，使某詞在某類別的訓練資料中從未出現時，仍有非零的條件機率。 [scikit-learn 樸素貝氏](https://scikit-learn.org/stable/modules/naive_bayes.html)

## 從樣本分布讀後驗分類邊界

![兩類感測樣本、類別平均位置與 Gaussian Naive Bayes 等後驗機率邊界](./study-plot.png)

橫軸、縱軸分別是標準化後的溫度和振動，叉形大點是各類的樣本平均。藍類在振動方向分布較寬，橘類的溫度方向分布較寬。高斯樸素貝氏為每一類的每一欄分別估計平均與變異。圖上的深色曲線表示兩類後驗機率相等，顏色較深的區域表示模型較偏向該色對應的類別。不同類別對應的變異量相異時，兩項二次函數相減可形成彎曲的分類邊界。

### 一筆樣本怎麼計分

假設 A、B 的先驗都是 0.5。某筆輸入在 A 的溫度與振動條件密度分別是 0.6 和 0.2，在 B 則是 0.3 和 0.5。相乘得到未正規化的分數。

| 類別 | 先驗 × 溫度密度 × 振動密度 | 正規化後約為 |
| --- | ---: | ---: |
| A | `0.5 × 0.6 × 0.2 = 0.060` | 0.444 |
| B | `0.5 × 0.3 × 0.5 = 0.075` | 0.556 |

這筆會判成 B。圖示的高斯模型會對每筆輸入做這類計分，程式通常使用對數相加。若溫度和振動都受到相同負載影響，即使已給定類別仍高度相關，兩項證據就可能被分別計入。可以用類別內的散布圖檢查相關性，再用驗證資料看機率估計是否過於集中。

## 應用實例與用法

### 用詞頻分類新聞主題

McCallum 與 Nigam 在文字分類研究中比較了兩種表示。一種記錄每個詞有沒有出現，另一種依詞的出現次數建立模型。他們在多個文字集合評估這兩種樸素貝氏方法，其中包括 Reuters 新聞的主題分類。這讓同一篇含有多個財經關鍵字的文章，可以用不同方式累計類別證據。 [McCallum 與 Nigam 的文字分類論文](https://www.cse.iitb.ac.in/~soumen/readings/papers/McCallumN1998event.pdf)

1. 若要做單標籤教學實作，可先選兩個主題。用訓練文件建立詞彙表，分別製作有無出現的向量，以及記錄次數的向量。
2. 用 `BernoulliNB` 處理前者，`MultinomialNB` 處理後者。比較對同一份驗證資料的結果，也可改動平滑參數觀察低頻詞的影響。
3. 查看各主題的精確率與召回率。遇到誤判可以追查是否有少數頻繁重複的詞主導分類，或文章本身有跨主題內容。

## 可直接執行的 Python 範例

先安裝 `python -m pip install numpy scikit-learn`。用相同亂數種子產生圖中的兩群溫度、振動樣本，並保留四分之一的資料。這裡用 Gaussian Naive Bayes 處理連續測量值。

```python
import numpy as np
from sklearn.metrics import accuracy_score, log_loss
from sklearn.model_selection import train_test_split
from sklearn.naive_bayes import GaussianNB

rng = np.random.default_rng(9)
class_a = rng.normal((-1.15, -0.1), (0.55, 1.05), size=(34, 2))
class_b = rng.normal((0.8, 0.6), (1.03, 0.54), size=(34, 2))
features = np.vstack((class_a, class_b))
labels = np.repeat(["A", "B"], 34)
x_train, x_test, y_train, y_test = train_test_split(
    features, labels, test_size=0.25, stratify=labels, random_state=42
)

model = GaussianNB(var_smoothing=1e-9).fit(x_train, y_train)
predictions = model.predict(x_test)
probabilities = model.predict_proba(x_test)
query = [[0.0, 0.8]]
print("類別順序", model.classes_)
print("每類的溫度及振動平均", model.theta_.round(3))
print("待判樣本", model.predict(query)[0], model.predict_proba(query)[0].round(3))
print(f"測試準確率 {accuracy_score(y_test, predictions):.3f}")
print(f"測試對數損失 {log_loss(y_test, probabilities, labels=model.classes_):.3f}")
```

- `var_smoothing` 為估計出的變異加上小量，避免某個類別的某欄幾乎固定時，機率計算不穩定。可從預設值開始，在驗證資料比較 `1e-9、1e-7、1e-5` 的對數損失。
- `priors` 可指定部署環境中已知的類別比例，按照 `classes_` 的排序提供。預設由訓練資料的類別頻率估計。
- 準確率只看預測類別。對數損失會將過度自信的誤判反映在分數中。需要使用機率做決策時，可比較兩者。
