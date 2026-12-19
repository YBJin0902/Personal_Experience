# 多層感知器（Multilayer Perceptron，MLP）

## 介紹

MLP 由輸入特徵、多個全連接層與輸出層組成。全連接層中的每一個神經元會讀取上一層的所有輸出。加入非線性啟用函數後，數個層可以組合成較複雜的分類邊界。這種結構可直接接收一筆固定長度的量測向量。

## 架構

圖中採用面板辨識程式的預設模型結構。Dropout 位於隱藏層之後，作用於訓練階段。 [面板辨識 MLP 原始碼](../../../RockChip_research/workspace/NPU/host-pc-model/MLP.py)

```mermaid
flowchart TD
    I["5 個色彩量測特徵"] --> N["Normalization"]
    N --> A["Dense 64 與 ReLU"]
    A --> D1["Dropout"]
    D1 --> B["Dense 64 與 ReLU"]
    B --> D2["Dropout"]
    D2 --> C["Dense 64 與 ReLU"]
    C --> D3["Dropout"]
    D3 --> O["Dense 10 與 Softmax"]
```

## 原理與說明

單層常寫成 $h=\phi(Wx+b)$。矩陣 $W$ 把所有輸入組合起來，偏置 $b$ 平移結果，啟用函數 $\phi$ 再產生非線性輸出。以 ReLU 為例，輸入 -2 會輸出 0，輸入 3 會輸出 3。各層訓練時透過反向傳播取得梯度，再由最佳化器更新權重。 [Keras Dense 層](https://keras.io/api/layers/core_layers/dense/)

全連接層的參數量為 `輸入數 × 輸出數 + 輸出數`。面板 MLP 的第一個 Dense 從 5 個特徵接到 64 個神經元，因此有 `5 × 64 + 64 = 384` 個可訓練參數。

## 應用實例與用法

1. 將 CA310 的每筆量測依 `X、Y、Lv、x、y` 順序整理成向量，以實驗設定的顏色作為標籤。
2. 用訓練集估計正規化參數，再使用多類別交叉熵訓練。評估時對照混淆矩陣，檢查哪些顏色容易被相互誤判。
3. 部署時以相同的特徵順序輸入量測值。取得輸出分數後，使用訓練時的類別映射將最大分數的索引還原成顏色名稱。
