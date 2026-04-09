# 企業內部 Gemma 4 31B 高效能推論架構：建置與測試指南

本指南將引導您透過 Terraform 建立 GCP 基礎設施，並在 GKE 上部署具備 Inference Gateway (IGW) 與 GCS FUSE 加速掛載的 vLLM 推論叢集。

## 階段一：建立基礎設施 (Terraform)

此階段將建立 GKE Standard 叢集 (包含 Gateway API 與 GCS FUSE 支援)、專屬的 L4 GPU Node Pool (`g2-standard-48`)，以及存放模型權重的 GCS Bucket。

### 1. 初始化與驗證 Terraform
在執行任何變更前，請先初始化 Terraform 並驗證配置檔的語法。

```bash
cd terraform
terraform init
terraform validate
```
*預期輸出：`Success! The configuration is valid.`*

### 2. 預覽與套用基礎設施變更
將 `<YOUR_PROJECT_ID>` 替換為您的 GCP 專案 ID (例如 `my-company-ai-project`)。

```bash
# 預覽將要建立的 GCP 資源
terraform plan -var="project_id=<YOUR_PROJECT_ID>"

# 確認無誤後，正式建立資源 (過程約需 10-15 分鐘)
terraform apply -var="project_id=<YOUR_PROJECT_ID>"
```

### 3. 紀錄關鍵輸出並上傳模型
執行完成後，Terraform 會輸出兩個重要資訊，請將其記錄下來：
*   **`model_bucket_name`**: (例如 `gemma-4-31b-weights-a1b2c3d4`)
*   **`gcp_service_account_email`**: (例如 `gke-vllm-gcs-fuse@...`)

**重要後續步驟：** 請將您的 Gemma 4 31B 模型權重 (HuggingFace 格式) 上傳至剛建立的 GCS Bucket 根目錄中。

---

## 階段二：部署 Kubernetes 資源與模型掛載

此階段將部署 vLLM 推論引擎，並驗證 GCS FUSE 是否成功將數十 GB 的模型「秒級」掛載至 GPU 節點。

### 1. 連線至 GKE 叢集
取得 Kubeconfig 以便使用 `kubectl` 操作叢集。
```bash
gcloud container clusters get-credentials ai-inference-cluster --region us-central1 --project <YOUR_PROJECT_ID>
```

### 2. 更新並套用 K8s 配置檔
在套用 `k8s/01-vllm-deployment.yaml` 之前，請務必開啟該檔案並修改以下兩處：
1.  將 `<PROJECT_ID>` 替換為您的專案 ID (位於 ServiceAccount 註解)。
2.  將 `<BUCKET_NAME>` 替換為上一步 Terraform 輸出的 Bucket 名稱。

套用部署設定：
```bash
cd ..
kubectl apply -f k8s/01-vllm-deployment.yaml
```

### 3. 驗證 GCS FUSE 秒級掛載與 GPU 資源
觀察 Pod 啟動狀況。由於我們使用 GCS FUSE，Pod 應該在極短時間內進入 `Running` 狀態 (不需漫長下載映像檔的時間)。
```bash
kubectl get pods -l app=vllm-gemma -w
```

當 Pod 處於 `Running` 後，進入容器內部驗證 GPU 是否被正確識別與佔用 (4 張 L4 GPU，且 VRAM 使用率達 95%)：
```bash
kubectl exec -it deployment/gemma-4-31b-deployment -- bash
nvidia-smi
exit
```

---

## 階段三：部署與驗證 Inference Gateway (IGW)

這是本架構的核心，驗證 GKE 的原生 Gateway API 是否能正確進行基於 Prefix-Cache 的智慧路由。

### 1. 部署 Gateway 相關 CRD
套用 `InferencePool`, `InferenceModel`, `Gateway` 以及 `HTTPRoute` 設定。
```bash
kubectl apply -f k8s/02-inference-gateway.yaml
```

等待 Gateway 分配內部 IP (這可能需要 1-2 分鐘)：
```bash
kubectl get gateway ai-inference-gateway
# 記錄下 ADDRESS 欄位顯示的 IP (例如 10.x.x.x)
```

### 2. 啟動測試 Pod 發送推論請求
由於我們建立的是內部負載平衡器 (ILB)，只能從 VPC 內部存取。我們在叢集內啟動一個臨時的 curl 容器來測試。

```bash
kubectl run curl-test --image=curlimages/curl -it --rm -- sh
```

在測試 Pod 內，將 `$GATEWAY_IP` 替換為剛才取得的 Gateway IP，並發送相容於 OpenAI 格式的 API 請求：
```bash
curl -X POST http://<GATEWAY_IP>/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "gemma-4-31b",
    "messages": [{"role": "user", "content": "你好，請簡短介紹 Kuberentes 架構。"}],
    "max_tokens": 150
  }'
```
**預期結果：** 您應該能收到 Gemma 模型產生的完整 JSON 回覆。這代表從 Gateway 路由到後端 vLLM 的完整資料流已打通。

### 3. (進階) 驗證 Prefix-Cache 路由機制
為了驗證 IGW 的最大價值 (智慧分流)，您可以將 vLLM 擴容至 2 個 Pod：
```bash
kubectl scale deployment gemma-4-31b-deployment --replicas=2
```
等待第二個 Pod 也載入模型完畢。接著，連續發送數個**帶有極長相同前綴 (例如：數千字的系統 prompt)**，但最後一句問題稍微不同的請求。

透過觀察兩個 Pod 的日誌：
```bash
kubectl logs -l app=vllm-gemma
```
**驗證成功標準：** 您會發現 GKE IGW 非常聰明地將這幾個擁有相同長前綴的請求，大多導向了**同一個 Pod** (因為它的 Cache 是熱的)，這證明了 **Prefix-Cache Aware Routing** 正在為您的企業節省龐大的 VRAM 與運算延遲！