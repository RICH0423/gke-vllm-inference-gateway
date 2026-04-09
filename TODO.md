# TODO List: GKE vLLM Inference Architecture

## Phase 1: 基礎設施與核心部署 (已完成)
- [x] 撰寫架構規劃文件 (`plan.md`)
- [x] 建立 Terraform 配置檔 (`terraform/main.tf`): GKE Standard, L4 GPU Node Pool, GCS Bucket, Workload Identity.
- [x] 撰寫 vLLM Deployment YAML (`k8s/01-vllm-deployment.yaml`): GCS FUSE 整合, GPU 配置.
- [x] 撰寫 GKE Inference Gateway YAML (`k8s/02-inference-gateway.yaml`): `InferencePool`, `InferenceModel`, `Gateway`, `HTTPRoute`.
- [x] 撰寫建置與端到端測試指南 (`BUILD_TEST_GUIDE.md`).

## Phase 2: 自動擴縮容 (Autoscaling) - 待實作
- [ ] **設定 Google Managed Prometheus (GMP)**
  - 部署 `PodMonitor` CRD，定期抓取 vLLM 的 `/metrics` 端點。
- [ ] **部署 Custom Metrics Stackdriver Adapter**
  - 將 GMP 收集到的 vLLM 指標 (例如 `vllm:num_requests_waiting`) 曝露給 K8s 的 Custom Metrics API。
- [ ] **撰寫 HorizontalPodAutoscaler (HPA) YAML**
  - 基於 vLLM 等待隊列 (`vllm:num_requests_waiting`) 的平均值設定擴容閾值。
  - 設定 `minReplicas: 1`, `maxReplicas: 3` (對齊 Node Pool 的上限)。
- [ ] **壓力測試與驗證**
  - 使用壓測工具 (如 `hey` 或 `k6`) 模擬 100 人高併發請求。
  - 驗證 HPA 是否能正確觸發，且 Cluster Autoscaler 是否能自動申請新的 `g2-standard-48` 節點並啟動新的 Pod。

## Phase 3: 企業級管控層 (視需求選配) - 待實作
- [ ] **評估並導入 LiteLLM**
  - 作為 L7 應用閘道，處理企業內部 API Key 驗證、Token 計費與限流 (Rate Limiting)。
  - 設定 Semantic Caching (搭配 Redis) 攔截重複問題，減少進 GPU 的流量。
