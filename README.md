# GKE vLLM Inference Gateway for Gemma 4 31B

This project provides a high-performance, cost-effective inference architecture for deploying **Gemma 4 31B** on Google Kubernetes Engine (GKE). It leverages **vLLM** for optimized serving and the **GKE Inference Gateway** for intelligent, prefix-cache-aware traffic routing.

## 🏗️ System Architecture

```mermaid
graph TD
    subgraph "Google Cloud Project"
        subgraph "GCP VPC"
            subgraph "GKE Cluster (Standard)"
                direction TB
                
                subgraph "GPU Node Pool (g2-standard-48)"
                    direction LR
                    Node1[Node 1: 4x L4 GPU]
                    Node2[Node 2: 4x L4 GPU]
                end

                IGW[GKE Inference Gateway<br/>Gateway API / L7 ILB]
                IPool[InferencePool<br/>Queue-based LB]
                
                subgraph "vLLM Pods"
                    Pod1[vLLM Pod 1]
                    Pod2[vLLM Pod 2]
                end
            end

            GCS[Cloud Storage Bucket<br/>Gemma 4 31B Weights]
        end
    end

    Client([Internal Client]) -->|HTTP /v1| IGW
    IGW -->|Prefix-Cache Aware| IPool
    IPool --> Pod1
    IPool --> Pod2

    Pod1 -->|TP=4| Node1
    Pod2 -->|TP=4| Node2
    
    Pod1 -.->|GCS FUSE| GCS
    Pod2 -.->|GCS FUSE| GCS

    classDef gcp fill:#4285F4,stroke:#333,stroke-width:2px,color:#fff;
    classDef k8s fill:#326CE5,stroke:#333,stroke-width:2px,color:#fff;
    classDef storage fill:#FBBC05,stroke:#333,stroke-width:2px,color:#000;
    
    class GCS storage;
    class IGW,IPool,Pod1,Pod2 k8s;
```

## 🚀 Key Features

*   **Optimized Compute**: Uses `g2-standard-48` nodes with **4x NVIDIA L4 GPUs** (96GB VRAM total), providing the best price-performance ratio for 31B models.
*   **High-Throughput Inference**: Powered by **vLLM** with PagedAttention, Tensor Parallelism (`TP=4`), and Prefix Caching enabled.
*   **Intelligent Routing**: Employs the **GKE Inference Gateway (Gateway API)** for:
    *   **Prefix-Cache Aware Routing**: Directs similar requests to the same Pod to maximize KV cache hits.
    *   **Queue-based Load Balancing**: Prevents bottlenecks by routing traffic based on real-time vLLM queue depth.
*   **Rapid Model Deployment**: Uses **Cloud Storage FUSE CSI Driver** to mount 60GB+ model weights from GCS "instantly," avoiding slow container image pulls.
*   **Enterprise-Ready Scalability**: Infrastructure defined via **Terraform**, with planned support for Horizontal Pod Autoscaling (HPA) based on custom vLLM metrics.

---

## 📂 Project Structure

```text
.
├── .github/workflows/        # CI pipeline (Terraform validation, YAML lint)
├── terraform/                # Infrastructure as Code (GCP Resources)
│   ├── main.tf               # Root module — composes child modules
│   ├── variables.tf          # Input variables
│   ├── outputs.tf            # Output values
│   ├── terraform.tfvars.example  # Example variable values
│   └── modules/
│       ├── gke/              # GKE cluster & GPU node pool
│       ├── storage/          # GCS bucket for model weights
│       └── iam/              # Workload Identity & IAM bindings
├── k8s/                      # Kubernetes Manifests
│   ├── 01-vllm-deployment.yaml # vLLM Deployment with GCS FUSE
│   └── 02-inference-gateway.yaml # GKE Inference Gateway (IGW) setup
├── docs/                     # English documentation
│   ├── ARCHITECTURE.md       # Detailed architecture design
│   ├── BUILD_AND_TEST_GUIDE.md # Step-by-step setup & verification guide
│   └── ROADMAP.md            # Roadmap and pending features
├── plan.md                   # 架構規劃文件 (Architecture design, Chinese)
├── BUILD_TEST_GUIDE.md       # 建置與測試指南 (Build & test guide, Chinese)
└── TODO.md                   # 開發路線圖 (Roadmap, Chinese)
```

---

## 🛠️ Prerequisites

*   **Google Cloud Project** with billing enabled.
*   **GPU Quota**: Ensure you have quota for `NVIDIA_L4_GPUS` in your target region.
*   **Tools**: `gcloud`, `kubectl`, `terraform`.
*   **Model Weights**: Access to **Gemma 4 31B** weights (HuggingFace format).

---

## 🏁 Getting Started

### 1. Provision Infrastructure
Deploy the GKE cluster and required resources using Terraform.

```bash
cd terraform
terraform init
terraform apply -var="project_id=<YOUR_PROJECT_ID>"
```
*Take note of the `model_bucket_name` and `gcp_service_account_email` outputs.*

### 2. Upload Model Weights
Upload your Gemma 4 31B weights to the newly created GCS bucket.
```bash
gsutil -m cp -r ./gemma-4-31b gs://<BUCKET_NAME>/
```

### 3. Deploy vLLM to GKE
Update the placeholders in `k8s/01-vllm-deployment.yaml` with your Project ID and Bucket Name, then apply:
```bash
gcloud container clusters get-credentials ai-inference-cluster --region us-central1
kubectl apply -f k8s/01-vllm-deployment.yaml
```

### 4. Configure Inference Gateway
Deploy the intelligent routing layer:
```bash
kubectl apply -f k8s/02-inference-gateway.yaml
```

---

## 🧪 Verification & Testing

Since the Gateway uses an Internal Load Balancer (ILB), test it from within the VPC:

```bash
# Get Gateway IP
GATEWAY_IP=$(kubectl get gateway ai-inference-gateway -o jsonpath='{.status.addresses[0].value}')

# Run a test request via a temporary Pod
kubectl run curl-test --image=curlimages/curl -it --rm -- \
  curl -X POST http://$GATEWAY_IP/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "gemma-4-31b",
    "messages": [{"role": "user", "content": "Explain the benefits of GKE Inference Gateway."}],
    "max_tokens": 100
  }'
```

---

## 📈 Roadmap (See [docs/ROADMAP.md](docs/ROADMAP.md) or [TODO.md](TODO.md))
- [ ] Implement **Horizontal Pod Autoscaling (HPA)** using vLLM queue metrics.
- [ ] Integrate **Google Managed Prometheus** for deep observability.
- [ ] Evaluate **LiteLLM** for enterprise-grade API management (Keys, Quotas, Semantic Caching).

---

## 📝 License
This project is licensed under the Apache 2.0 License.
