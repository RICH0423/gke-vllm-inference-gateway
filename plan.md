# 企業內部 Gemma 4 31B 高效能推論架構規劃與設計 (基於 GKE)

## 專案背景與目標
為滿足企業內部約 100 名員工的 AI 應用需求，我們規劃於 Google Kubernetes Engine (GKE) 上部署 **Gemma 4 31B Dense** 大型語言模型。
考量到 31B 模型的參數量與高併發場景下 KV Cache 的記憶體消耗，本架構的核心目標為：
1.  **高性價比運算**：選擇最適當的 GPU 節點，最大化硬體投資報酬率。
2.  **極致效能與吞吐量**：利用 vLLM 的 PagedAttention 與 GKE 的原生智慧路由，最佳化首字延遲 (TTFT) 與 KV Cache 命中率。
3.  **自動彈性擴縮容 (Autoscaling)**：基於真實的推論負載指標自動增減 Pod 與 GPU 節點，在尖峰保證效能、離峰節省成本。

---

## 核心架構設計

### 1. 運算節點 (Node Pool) 規劃：`g2-standard-48`
*   **硬體配置**：每個節點配備 **4 張 NVIDIA L4 GPU (共 96GB VRAM)** 與 48 vCPU、192GB RAM。
*   **選擇原因**：Gemma 4 31B 權重約需 62GB VRAM。L4 GPU 是目前 GCP 上推論性價比最高的選擇。透過 vLLM 的張量平行 (Tensor Parallelism, `TP=4`)，我們將模型切分至 4 張 L4 GPU，剩餘約 34GB 的 VRAM 可專供 100 名員工的高併發 KV Cache 使用。

### 2. 推論引擎 (Inference Engine)：vLLM 最佳化設定
*   **版本**：使用最新版 vLLM 容器映像檔。
*   **張量平行 (TP)**：設定 `--tensor-parallel-size=4`。
*   **記憶體管理**：設定 `--gpu-memory-utilization=0.95`，將最大比例的 GPU 記憶體保留給 KV Cache。
*   **Prefix Caching**：啟用 `--enable-prefix-caching`，讓企業內常見的 System Prompt (如 RAG 背景設定) 能在不同請求間共享記憶體，大幅降低 VRAM 消耗。

### 3. 智慧流量路由：GKE Inference Gateway (IGW)
這是在多 Pod 環境下保持高效能的關鍵。我們放棄標準的 Kubernetes Service，改用 GCP 原生的 Inference Gateway。
*   **Prefix-Cache 感知路由**：IGW 能感知哪個 vLLM Pod 擁有特定 Prompt 前綴的快取，並將相似請求精準導向該 Pod，避免重複計算。
*   **Queue-based 負載均衡**：不再盲目輪詢 (Round-Robin)，而是讀取 vLLM 的即時隊列長度，將流量派給當下最閒置的 GPU 節點。

### 4. 模型權重存儲：GCS FUSE
*   **架構**：將 60GB+ 的 Gemma 模型權重存放在 Google Cloud Storage (GCS) Bucket。
*   **掛載機制**：在 GKE 中透過 **Cloud Storage FUSE CSI Driver** 將 Bucket 掛載到每個 vLLM Pod。
*   **效益**：避免將模型打包進 Docker Image 導致拉取緩慢，讓新擴容的節點能實現秒級掛載模型，加速 Auto-scaling 反應時間。

### 5. 監控驅動的擴縮容 (Autoscaling)
*   **指標採集**：透過 Google Managed Prometheus (GMP) 抓取 vLLM 的 `/metrics`。
*   **HPA (Pod 擴容)**：使用 Custom Metrics Adapter，當 `vllm:num_requests_waiting` (等待隊列) 平均值大於設定閾值 (例如：5) 時，自動增加 vLLM Pod 的數量 (例如：從 1 擴展至 3)。
*   **Cluster Autoscaler (節點擴容)**：當 HPA 觸發新 Pod 建立但叢集無可用 GPU 時，Cluster Autoscaler 會自動向 GCP 申請新的 `g2-standard-48` 節點。離峰時自動縮容至最小節點數。

---

## 架構拓樸圖 (Architecture Diagram)

```text
[ 企業內部員工 (100人) / 內部系統 API 呼叫 ]
        │
        ▼
[ Internal Application Load Balancer (GCP ILB) ]
        │
        ▼ (處理 SSL 卸載與內部網路防護)
============================================================
【智慧推論路由層 (Intelligent Routing Layer)】
============================================================
[ GKE Inference Gateway (Gateway API) ]
  - InferencePool: Gemma-4-31B-Pool
  - 策略 1: Prefix-Cache Aware Routing (最大化命中率)
  - 策略 2: Queue-based Load Balancing (避開壅塞節點)
        │
        ├──▶ (路由至快取熱度最高、隊列最空的 Pod)
        │
============================================================
【高效能運算層 (High-Performance Compute Layer)】
============================================================
[ GKE Cluster (Standard 模式, GPU Node Pool) ]
        │
        ├──▶ [ vLLM Pod 1 (Active)  ] ──(CSI 掛載)──▶ [ GCS Bucket: Gemma 模型權重 ]
        │       └─ Node: g2-standard-48 (4x L4 GPU, TP=4)
        │
        ├──▶ [ vLLM Pod 2 (Scaled)  ] ──(CSI 掛載)──▶ [ GCS Bucket: Gemma 模型權重 ]
        │       └─ Node: g2-standard-48 (4x L4 GPU, TP=4)
        │
============================================================
【監控與擴縮容層 (Observability & Autoscaling)】
============================================================
[ vLLM Pods ] ──(暴露 /metrics)──▶ [ Google Managed Prometheus ]
                                        │
                                        ▼ (vllm:num_requests_waiting)
                                [ Custom Metrics Adapter ]
                                        │
                                        ▼ (觸發擴縮容)
[ K8s HPA (Horizontal Pod Autoscaler) ] ──▶ [ GKE Cluster Autoscaler ] ──▶ (增減 GCP g2 節點)
```

---

## 實作步驟規劃 (Next Steps)

1.  **基礎設施準備 (Terraform/gcloud)**
    *   建立具備 GCS FUSE 支援與 Managed Prometheus 的 GKE 叢集。
    *   建立專屬的 `g2-standard-48` Node Pool，並開啟 Cluster Autoscaler (設定 min=1, max=3)。
    *   建立 GCS Bucket 並上傳 Gemma 4 31B 模型權重。
2.  **Kubernetes 資源部署 (YAML)**
    *   **Storage**: 設定 StorageClass 與 PersistentVolumeClaim，透過 FUSE 掛載 GCS。
    *   **Deployment**: 撰寫 vLLM 的 Deployment，配置 L4 GPU 資源限制與啟動參數 (`TP=4`, `prefix-caching`)。
    *   **Networking**: 部署 GKE Inference Gateway 相關的 CRD (`InferencePool`, `InferenceObjective`)，設定 Gateway API 路由。
    *   **Autoscaling**: 設定 `PodMonitor` (抓取指標) 與 `HorizontalPodAutoscaler` (基於等待隊列擴容)。
3.  **安全性與驗證**
    *   配置 IAM Workload Identity，讓 vLLM Pod 具備讀取 GCS 的權限。
    *   於內部網路透過 ILB 進行端到端 API 呼叫測試 (相容 OpenAI 格式)。
    *   實施壓力測試 (Load Testing)，驗證 HPA 與 Cluster Autoscaler 的觸發時間與正確性。