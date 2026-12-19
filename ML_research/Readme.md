# 簡介

## 什麼是機器學習？

假設你要讓電腦辨識錄音是狗吠、雨聲，還是引擎聲。一段錄音是一筆**樣本**，它的時間與頻率資訊可以轉成模型的輸入，已知的聲音類別則是**標籤**。訓練時，演算法利用多筆資料，調整模型如何把輸入轉成預測。第一次收到新錄音時，再用已訓練模型產生類別。這個從樣本學習並用到新資料的過程，就是機器學習（Machine Learning，ML）。

讀模型前，可以先辨認三個東西。**輸入**是目前拿得到的表格、影像或序列。**任務**決定答案的型態，例如辨識聲音要得到一個類別，是分類。估計發電量要得到數值，是迴歸。若只有一批 GPS 座標並想找聚集區，可以做分群。**評估**則決定怎麼檢查結果：分類可看哪些類別容易互相誤判，迴歸可看平均差多少，分群可檢查同一群是否對應合理的現象。

## 訓練、評估與推論

以有標籤的分類任務來看，從收集資料到使用模型，大致會經過以下步驟。

1. **準備資料**。收集輸入資料，標註正確類別，再分成訓練、驗證和測試資料。
2. **訓練（Training）**。用訓練資料建立模型。以神經網路為例，演算法會根據預測結果和標籤之間的誤差調整模型參數。
3. **評估（Evaluation）**。用驗證資料比較模型或調整設定，再用保留的測試資料評估選定的模型在未見資料上的表現。
4. **推論（Inference）**。使用訓練好的模型處理新的輸入，產生預測結果。

模型能對訓練時沒看過的資料做出可靠預測，這種能力稱為**泛化（Generalization）**。因此，即使模型在訓練資料上的準確率很高，也要靠保留的測試資料來估計它遇到新資料時的表現。

## 用面板顏色辨識來理解

以我的 Mini LED 面板檢測專案為例，可以把色彩分析儀的量測值當作模型輸入，把量測時設定的顏色當作標籤。訓練完成後，RK3588 的 NPU 會對新的量測資料進行推論，輸出各個顏色類別的信心分數。 [Mini LED 面板檢測專案](../RockChip_research/workspace/Panel_Detection_System/Readme.md)

</br>

# 各種機器學習模型與用法

選模型時，可以先問三件事。資料有沒有標籤？輸入是一列量測數值、一張影像，還是一段有順序的訊號？最後希望得到類別、連續數值，還是資料分群？這些問題會直接影響模型的選擇。

## 怎麼讀樣本分布與模型結果

先確認橫軸和縱軸代表哪個特徵，再看點的形狀、背景顏色和界線。二維分類圖通常會把實際樣本畫成點，把模型對平面上各個位置的預測畫成底色。樣本的顏色和所在區域的預測不同時，可以回頭檢查它是訓練誤判、測試誤判，還是兩類本來就重疊。

- **分類**。沿決策邊界看哪些點容易跨過界線，再看調整機率門檻或鄰居數會讓哪些樣本改變類別。可從[邏輯斯迴歸](./Supervised_Learning/Logistic_Regression/Readme.md)與 [K 最近鄰](./Supervised_Learning/KNN/Readme.md)的對照圖開始。
- **迴歸**。從同一個橫座標量測實際點和預測線的垂直差，就是該點的殘差。可用[線性迴歸](./Supervised_Learning/Linear_Regression/Readme.md)的算例練習。
- **分群與降維**。分群圖的顏色由演算法分配，可回查原始資料確認群別的意義。把多維量測投影到二維後，重疊的點也可能在被省略的特徵上不同。可比較 [DBSCAN](./Unsupervised_Learning/DBSCAN/Readme.md) 的鄰域圖與 [PCA](./Unsupervised_Learning/PCA/Readme.md) 的投影圖。

詳細筆記中的圖使用教學樣本。把讀圖方法帶到專案時，應以同一批保留資料和實際量測條件比較模型。若部署在目標板，另外記錄推論延遲與記憶體。

## 傳統監督式模型

下列模型多以一列特徵作為一筆輸入，例如一組色彩量測值、一次設備讀值，或一封郵件的詞頻。訓練時，每筆資料要有對應的類別或目標數值。 [scikit-learn 監督式學習文件](https://scikit-learn.org/stable/supervised_learning.html)

### [線性迴歸（Linear Regression）](./Supervised_Learning/Linear_Regression/Readme.md)

模型用各項特徵的加權和預測一個數值。適合做連續值預測的基準，例如用 LED 驅動電流與溫度預估亮度。把電流和溫度當作輸入，實測亮度當作目標，訓練後輸入新的條件就能得到亮度估計。可用平均絕對誤差（MAE）查看預測平均偏離多少。

### [邏輯斯迴歸（Logistic Regression）](./Supervised_Learning/Logistic_Regression/Readme.md)

模型將特徵的加權分數轉成類別機率，可用於二元或多類別分類。例如用設備量測值估計產品瑕疵的機率，再依需求設定判定門檻。適合當作表格分類的起點，也方便觀察各特徵對分類分數的影響。

### [K 最近鄰（K-Nearest Neighbors，KNN）](./Supervised_Learning/KNN/Readme.md)

預測時先找出距離新資料最近的 `k` 筆已標註資料，分類時再依鄰居的類別投票。例如用已知顏色的量測向量比對新的量測值。由於距離會受特徵尺度影響，可先在訓練資料上估計標準化參數，再套用到推論資料。資料量變大時，也要量測搜尋鄰居所需的時間。

### [樸素貝氏（Naive Bayes）](./Supervised_Learning/Naive_Bayes/Readme.md)

模型根據各特徵在不同類別中的出現情形，估計輸入較可能屬於哪一類。它在給定類別後把各特徵視為彼此獨立。例如做垃圾郵件分類時，可將每封郵件轉成詞頻向量，再用 Multinomial Naive Bayes 學習各類別的詞頻分布。

### [支援向量機（Support Vector Machine，SVM）](./Supervised_Learning/SVM/Readme.md)

SVM 會尋找一條分類邊界，讓最靠近邊界的樣本與邊界維持較大間隔。若特徵需要曲線才能分開，可使用 RBF 核函數。一個典型用法是先將感測特徵標準化，再用 `SVC` 辨識機器的運轉狀態，並透過驗證資料調整 `C` 和 `gamma`。

### [決策樹（Decision Tree）](./Supervised_Learning/Decision_Tree/Readme.md)

決策樹會依特徵與門檻反覆分割資料，例如依序判斷溫度與振動值是否超出某個門檻，最後得到狀態類別或預測數值。適合需要追查每次判斷依據的情境。實作時可透過最大深度與葉節點的最少樣本數，避免規則過度貼合訓練資料。

### [隨機森林（Random Forest）](./Supervised_Learning/Random_Forest/Readme.md)

模型利用不同的重抽樣資料訓練多棵決策樹，分割時也會抽取部分特徵。分類可彙整各棵樹的預測，迴歸則取平均。適合用在感測或製程表格資料，作為單棵決策樹之後的比較對象。若模型要部署到板端，可一併比較樹的數量、深度、模型大小與推論時間。

### [梯度提升樹（Gradient Boosted Trees）](./Supervised_Learning/Gradient_Boosted_Trees/Readme.md)

模型依序加入決策樹，每一棵新樹都用來改善目前模型的預測。適合用於表格資料的非線性分類或迴歸，例如用多項製程參數預測良率。可以從較淺的樹開始，再用驗證資料調整學習率和樹的數量。

## 非監督式方法

手上只有量測資料時，可以先觀察資料的群集或找出主要變化方向。分群結果可作為後續檢查與標註的依據。 [scikit-learn 分群文件](https://scikit-learn.org/stable/modules/clustering.html)

| 方法 | 原理 | 典型用法 |
| --- | --- | --- |
| [K-means](./Unsupervised_Learning/K_means/Readme.md) | 將資料指派給最近的群中心，再反覆更新中心位置。 | 先設定群數 `k`，依多項量測數值將運轉記錄分群。當各項特徵的單位差異很大時，先確認是否需要縮放。 |
| [DBSCAN](./Unsupervised_Learning/DBSCAN/Readme.md) | 依鄰近樣本的密度找出群集，將未併入任何群的點標為雜訊。 | 群集形狀不規則時，可調整鄰域距離 `eps` 與最少樣本數 `min_samples`，再人工檢查被標為雜訊的量測。 |
| [主成分分析（PCA）](./Unsupervised_Learning/PCA/Readme.md) | 將多個特徵投影到少數幾個保留較多資料變異的方向。 | 把多維感測資料投影到二維觀察分布，也可以將降維結果當成分類或迴歸模型的輸入。 |

## 常見神經網路

### [多層感知器（Multilayer Perceptron，MLP）](./Neural_Networks/MLP/Readme.md)

MLP 將固定長度的輸入向量送過多層全連接層與非線性啟用函數。適合這份筆記前面提到的面板顏色辨識。一筆色彩量測可整理成五個數值交給網路，最後輸出各顏色類別的分數。輸入特徵的順序和縮放方式要在訓練與部署時保持一致。 [面板辨識 MLP 實作](../RockChip_research/workspace/NPU/host-pc-model/MLP.py)

### [卷積神經網路（Convolutional Neural Network，CNN）](./Neural_Networks/CNN/Readme.md)

CNN 讓同一組卷積核在輸入的不同位置擷取局部特徵。例如做面板影像瑕疵辨識，可以用 2D CNN 擷取邊緣、亮斑與紋理，再由分類層輸出瑕疵類別。一維的振動或聲音波形也可以用 1D CNN，讓卷積核沿時間軸找出局部變化。

### [殘差網路（Residual Network，ResNet）](./Neural_Networks/ResNet/Readme.md)

殘差區塊透過捷徑連接保留輸入，讓區塊學習要加到輸入上的變化。最簡單的形式可以寫成 `y = x + F(x)`。原始 ResNet 將這個做法用於影像 CNN，方便訓練更深的網路。我的 RK3588 面板辨識實驗則將殘差連接用在全連接層上，讓網路處理量測向量。 [ResNet 原始論文](https://arxiv.org/abs/1512.03385) · [面板辨識殘差網路實作](../RockChip_research/workspace/NPU/host-pc-model/ResNet-10L.py)

### 循環神經網路（[RNN](./Neural_Networks/RNN/Readme.md)、[LSTM](./Neural_Networks/LSTM/Readme.md)、[GRU](./Neural_Networks/GRU/Readme.md)）

RNN 依序處理輸入，並把前一步的狀態帶到下一步。LSTM 和 GRU 用閘門控制狀態的更新與保留。若手上有每秒一筆的溫度和振動資料，可以取連續 60 筆組成一個視窗，再用 LSTM 判斷這一段屬於哪種運轉狀態。評估時可按時間或裝置切分，避免重疊視窗分散到訓練與測試資料。

### [Transformer](./Neural_Networks/Transformer/Readme.md)

Transformer 透過注意力機制，依任務與遮罩設計，讓序列中的位置參考其他位置的資訊。文字分類可把字詞或子詞轉成 token，再用模型產生整段文字的類別。做影像分類時，也可以把影像切成小區塊作為輸入。如果要跑在邊緣裝置，可先用預期的輸入長度量測記憶體用量與延遲。 [Transformer 原始論文](https://arxiv.org/abs/1706.03762)

## 用同一份資料比較分類模型

用 scikit-learn 內建的鳶尾花資料跑一次。當中的花萼與花瓣量測值是輸入，品種是標籤。先保留測試集，再用其餘資料做交叉驗證來選模型。`Pipeline` 會在每一折的訓練資料上估計標準化參數，讓驗證資料不會參與這一步。 [scikit-learn Pipeline 文件](https://scikit-learn.org/stable/modules/compose.html)

```python
from sklearn.datasets import load_iris
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score
from sklearn.model_selection import cross_val_score, train_test_split
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

X, y = load_iris(return_X_y=True)
X_train, X_test, y_train, y_test = train_test_split(
    X, y, test_size=0.2, stratify=y, random_state=42
)

models = {
    "Logistic Regression": make_pipeline(
        StandardScaler(), LogisticRegression(max_iter=1000)
    ),
    "Random Forest": RandomForestClassifier(n_estimators=100, random_state=42),
}

validation_scores = {}
for name, model in models.items():
    scores = cross_val_score(model, X_train, y_train, cv=5, scoring="accuracy")
    validation_scores[name] = scores.mean()
    print(f"{name} 驗證準確率：{scores.mean():.3f}")

best_name = max(validation_scores, key=validation_scores.get)
best_model = models[best_name]
best_model.fit(X_train, y_train)
predictions = best_model.predict(X_test)

print(f"選定模型：{best_name}")
print(f"測試準確率：{accuracy_score(y_test, predictions):.3f}")
```

換成面板量測資料時，可用同樣的比較流程，並查看每種顏色的辨識率和混淆矩陣。若同一塊面板有多次量測，可依面板切分資料，評估模型換到未見過的面板時表現如何。部署到板端前，再量測推論延遲、記憶體用量與模型大小。

# [模型壓縮（Model Compression）](./Model_Compression/Readme.md)
