# Transformer

## 介紹

讀到「電流下降，因此判為異常」時，「異常」的意思與前面的「電流」和「下降」有關。**Transformer**利用注意力，讓每個位置向其他允許參考的位置取資訊。它會依目前要處理的 token，算出對不同位置的參考比例，再合併關聯資訊。

### 一個注意力頭在算什麼

1. **表示輸入**。將文字切成 token，轉為向量，並帶入位置資訊。對於同樣的詞，詞序不同也可能有不同語意。
2. **替一個位置找關聯**。此位置的 Query 會與各個位置的 Key 算相似分數，再用 softmax 換成一列權重。權重總和為 1。
3. **依權重合併內容**。把其他位置的 Value 乘上對應權重後相加，得到這個位置的新表示。每個位置都可以有不同的權重分配。多頭注意力讓模型用多組投影各自做相同類型的運算，再將結果合在一起。

### 遮罩決定哪些位置可以被參考

整段文字分類常使用雙向注意力，讓一個字詞能結合前後文。逐詞生成則用因果遮罩限制每個位置只參考自己與它前面的 token。這樣在預測下一個詞時，模型可用的內容和部署時實際看得到的前文相符。 [Transformer 原始論文](https://arxiv.org/abs/1706.03762)

### 在 GIF 中一列一列讀注意力

![逐列填入因果遮罩的注意力權重，橘框標出目前查詢位置，破折號標示未來位置](./intro.gif)

橘框的整列屬於同一個 Query，欄是它可能看的 Key。動畫從最前面的「量測」開始，它只允許參考自己。走到「電流」時，可以分配給「量測」或「電流」，後面三欄是遮罩。最後的「異常」可以看見所有較早的位置，因此這列中對「下降」的參考權重較高。圖上每格讀到的是該頭的加權比例。

## 架構

下圖以文字分類常用的 Encoder 為例。Encoder 區塊會重複多次，每次在注意力和前饋層之後使用殘差連接與正規化。實作可以依模型採用不同的正規化順序。

```mermaid
flowchart TD
    I["輸入文字"] --> T["切成 token 並轉為向量"]
    T --> P["加入位置資訊"]
    P --> A["多頭自注意力"]
    A --> R1["殘差相加與正規化"]
    P --> R1
    R1 --> F["逐位置的前饋網路"]
    F --> R2["殘差相加與正規化"]
    R1 --> R2
    R2 --> N["後續 Encoder 區塊"]
    N --> G["整合序列表示"]
    G --> C["分類輸出"]
```

## 原理與說明

自注意力從同一序列投影出查詢 $Q$、鍵 $K$、值 $V$。每個位置用 $Q$ 和各個 $K$ 計分，將分數轉成權重，再按權重加總 $V$。多頭注意力用數組不同的投影並行計算，最後再組合結果。

$$
\operatorname{Attention}(Q,K,V)=\operatorname{softmax}\left(\frac{QK^\top}{\sqrt{d_k}}\right)V
$$

例如某位置對兩個 token 得到權重 0.75 與 0.25，而其對應的兩個值向量為 $(2,0)$、$(0,4)$，加權結果就是 $(1.5,1)$。遮罩可以限制哪些位置參與計算，例如跳過補齊長度的 token，或在自回歸預測時只看當前及更早的位置。 [Transformer 原始論文](https://arxiv.org/abs/1706.03762)

## 用熱圖追蹤一個查詢看了哪些位置

![雙向注意力與因果遮罩注意力矩陣，橘框標出異常對每個鍵位置的權重](./study-plot.png)

每一列代表一個查詢位置，每一欄代表一個鍵位置，深色表示注意力權重較高。這是單一注意力頭的教學矩陣，各列在未四捨五入前的和為 1。雙向圖中，「異常」這列對「下降」的權重約 0.49，因此組合這一列的輸出時，「下降」位置的值向量權重最大。輸出仍需把所有允許位置的值向量依各自權重加總。

### 遮罩會改變哪些權重

因果遮罩讓一筆 Query 只看當前和更早的 Key。例如查詢「電流」時，左圖可參考稍後的「下降」，右圖這一格被遮住。重新套用 softmax 後，權重只分配在「量測」與「電流」，兩者加總為 1。最後一列「異常」沒有更晚的位置，因此兩張圖的這一列相同。

### 從矩陣形狀推回運算量

若序列長度是 $L$，單一注意力頭的查詢與鍵之間有 $L\times L$ 組配對。圖中 $L=5$，每頭有 25 個分數。若把序列長度從 128 拉到 256，完整注意力的配對數會變成 4 倍。對面板影像的 patch 序列也是同一個道理。讀熱圖時可先核對遮罩與 token 排列，再用實際序列長度量測記憶體與延遲。注意力權重說明這一層如何混合位置資訊，完整分類仍要看後續層的輸出。

## 應用實例與用法

### BERT 從一段文章找出答案位置

Devlin 等人的 BERT 研究使用雙向 Transformer Encoder，並在 SQuAD 上做抽取式問答。模型同時讀問題與文章，例如「展覽何時開始？」和一段活動說明。模型為文章中的 token 估計答案起點與終點，將選出的範圍轉回可讀的答案。 [BERT 論文與 SQuAD 實驗](https://aclanthology.org/N19-1423/)

1. 用同一個 tokenizer 將問題與段落編碼，將資料提供的答案起訖位置對應到 token。模型的輸出層分別預測起點與終點。
2. 在保留問題上，用 Exact Match 檢查完整答案是否吻合，並用詞元的 F1 了解部分重疊的情況。
3. 遇到長段落時可觀察截斷的位置，確認答案仍在模型能看到的範圍。若篇章中有相近的多個日期或名稱，可以專門檢查模型是否選到和提問相符的那一處。

## 可直接執行的 Python 範例

先安裝 `python -m pip install torch`，即可在 CPU 執行。使用注意力圖中的五個詞建立序列，再排列它們的位置。分類規則是「下降」出現在「異常」之前時輸出 1，反之輸出 0。圖中序列另外留作推論，圖中手填的注意力權重可作為讀圖參照。程式訓練的是序列分類器。[PyTorch TransformerEncoderLayer 文件](https://docs.pytorch.org/docs/2.16/generated/torch.nn.TransformerEncoderLayer.html)

```python
from itertools import permutations

import torch
from torch import nn

torch.manual_seed(42)
torch.set_num_threads(1)
words = ["量測", "電流", "下降", "判為", "異常"]
chart_sequence = tuple(range(len(words)))
sequences = [order for order in permutations(chart_sequence) if order != chart_sequence]
features = torch.tensor(sequences, dtype=torch.long)
labels = torch.tensor([int(order.index(2) < order.index(4)) for order in sequences])
order = torch.randperm(len(features), generator=torch.Generator().manual_seed(11))
train_rows, test_rows = order[:90], order[90:]
x_train, y_train = features[train_rows], labels[train_rows]
x_test, y_test = features[test_rows], labels[test_rows]


class SequenceClassifier(nn.Module):
    def __init__(self, vocab_size, sequence_length, width=16, heads=2):
        super().__init__()
        self.token_embedding = nn.Embedding(vocab_size, width)
        self.position_embedding = nn.Embedding(sequence_length, width)
        self.encoder = nn.TransformerEncoderLayer(
            d_model=width, nhead=heads, dim_feedforward=32, dropout=0.0, batch_first=True
        )
        self.classifier = nn.Linear(width, 2)

    def forward(self, token_ids):
        positions = torch.arange(token_ids.size(1), device=token_ids.device)
        hidden = self.token_embedding(token_ids) + self.position_embedding(positions)
        encoded = self.encoder(hidden)
        return self.classifier(encoded.mean(dim=1))


model = SequenceClassifier(vocab_size=len(words), sequence_length=len(words))
optimizer = torch.optim.Adam(model.parameters(), lr=0.01)
loss_fn = nn.CrossEntropyLoss()
model.train()
for _ in range(200):
    optimizer.zero_grad()
    loss = loss_fn(model(x_train), y_train)
    loss.backward()
    optimizer.step()

model.eval()
with torch.inference_mode():
    predictions = model(x_test).argmax(dim=1)
    accuracy = (predictions == y_test).float().mean().item()
    chart_probabilities = model(torch.tensor([chart_sequence])).softmax(dim=1)[0]
    print(f"保留序列的測試準確率 {accuracy:.3f}")
    print("圖中序列", " ".join(words[index] for index in chart_sequence))
    print(f"圖中序列的預測類別 {chart_probabilities.argmax().item()}")
    print(f"類別 1 機率 {chart_probabilities[1].item():.3f}")
```

- `width` 是嵌入與編碼表示的維度，須可被 `heads` 整除。可固定 `width=16`、比較 `heads=1、2、4`。
- `dim_feedforward` 是編碼器內前饋網路的中間寬度。可先比較 `16、32、64`，同時記錄模型大小和驗證表現。
- 這個任務的標籤由位置決定。可比較有無位置向量時的驗證準確率。若換成不同序列長度，記得一起調整位置嵌入容量。實際文字若有填充位置，還需把遮罩傳給編碼器。
