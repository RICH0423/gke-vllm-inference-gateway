# Enterprise Gemma 4 31B High-Performance Inference Architecture on GKE

## Project Background & Goals

To serve the AI needs of approximately 100 internal employees, we deploy the **Gemma 4 31B Dense** large language model on Google Kubernetes Engine (GKE). Given the 31B model's parameter count and the KV Cache memory demands under high concurrency, the core objectives of this architecture are:

1. **Cost-Effective Compute**: Select the most appropriate GPU nodes to maximize hardware ROI.
2. **Maximum Performance & Throughput**: Leverage vLLM's PagedAttention and GKE's native intelligent routing to optimize Time-To-First-Token (TTFT) and KV Cache hit rate.
3. **Automatic Elastic Scaling (Autoscaling)**: Automatically scale Pods and GPU nodes based on real inference load metrics — guarantee performance during peak hours, save costs during off-peak hours.

---

## Core Architecture Design

### 1. Compute Nodes (Node Pool): `g2-standard-48`

* **Hardware**: Each node has **4x NVIDIA L4 GPUs (96 GB VRAM total)**, 48 vCPUs, and 192 GB RAM.
* **Rationale**: Gemma 4 31B weights require ~62 GB VRAM. The L4 GPU offers the best inference price-performance on GCP. Using vLLM Tensor Parallelism (`TP=4`), the model is sharded across 4 L4 GPUs, leaving ~34 GB of VRAM dedicated to KV Cache for 100 concurrent users.

### 2. Inference Engine: vLLM Optimized Configuration

* **Image**: Latest vLLM container image.
* **Tensor Parallelism (TP)**: `--tensor-parallel-size=4`.
* **Memory Management**: `--gpu-memory-utilization=0.95` — reserves the maximum proportion of GPU memory for KV Cache.
* **Prefix Caching**: `--enable-prefix-caching` — allows common enterprise system prompts (e.g., RAG context) to share memory across requests, dramatically reducing VRAM consumption.

### 3. Intelligent Traffic Routing: GKE Inference Gateway (IGW)

This is the key to maintaining high performance in a multi-Pod environment. Instead of a standard Kubernetes Service, we use GCP's native Inference Gateway.

* **Prefix-Cache Aware Routing**: The IGW detects which vLLM Pod has cached a specific prompt prefix and routes similar requests to that Pod, avoiding redundant computation.
* **Queue-based Load Balancing**: Instead of blind round-robin, it reads vLLM's real-time queue depth and routes traffic to the least-busy GPU node.

### 4. Model Weight Storage: GCS FUSE

* **Architecture**: Store 60 GB+ Gemma model weights in a Google Cloud Storage (GCS) Bucket.
* **Mount Mechanism**: Use the **Cloud Storage FUSE CSI Driver** in GKE to mount the bucket into each vLLM Pod.
* **Benefits**: Avoids packaging the model into a Docker image (which causes slow pulls). Newly scaled nodes can mount the model in seconds, accelerating autoscaling response time.

### 5. Monitoring-Driven Autoscaling

* **Metrics Collection**: Scrape vLLM's `/metrics` endpoint via Google Managed Prometheus (GMP).
* **HPA (Pod Scaling)**: Use the Custom Metrics Adapter. When `vllm:num_requests_waiting` (the waiting queue) average exceeds a threshold (e.g., 5), automatically increase vLLM Pod count (e.g., from 1 to 3).
* **Cluster Autoscaler (Node Scaling)**: When HPA triggers new Pods but the cluster has no available GPUs, the Cluster Autoscaler automatically provisions new `g2-standard-48` nodes from GCP. It scales down to the minimum node count during off-peak hours.

---

## Architecture Diagram

```text
[ Internal Employees (100) / Internal System API Calls ]
        |
        v
[ Internal Application Load Balancer (GCP ILB) ]
        |
        v (SSL termination & internal network protection)
============================================================
[ Intelligent Routing Layer ]
============================================================
[ GKE Inference Gateway (Gateway API) ]
  - InferencePool: Gemma-4-31B-Pool
  - Strategy 1: Prefix-Cache Aware Routing (maximize hit rate)
  - Strategy 2: Queue-based Load Balancing (avoid congested nodes)
        |
        |---> (route to the Pod with the hottest cache & shortest queue)
        |
============================================================
[ High-Performance Compute Layer ]
============================================================
[ GKE Cluster (Standard mode, GPU Node Pool) ]
        |
        |---> [ vLLM Pod 1 (Active)  ] --(CSI mount)--> [ GCS Bucket: Gemma Weights ]
        |       └─ Node: g2-standard-48 (4x L4 GPU, TP=4)
        |
        |---> [ vLLM Pod 2 (Scaled)  ] --(CSI mount)--> [ GCS Bucket: Gemma Weights ]
        |       └─ Node: g2-standard-48 (4x L4 GPU, TP=4)
        |
============================================================
[ Observability & Autoscaling Layer ]
============================================================
[ vLLM Pods ] --(expose /metrics)--> [ Google Managed Prometheus ]
                                        |
                                        v (vllm:num_requests_waiting)
                                [ Custom Metrics Adapter ]
                                        |
                                        v (trigger scaling)
[ K8s HPA (Horizontal Pod Autoscaler) ] --> [ GKE Cluster Autoscaler ] --> (add/remove GCP g2 nodes)
```

---

## Implementation Steps

1. **Infrastructure Setup (Terraform / gcloud)**
    * Create a GKE cluster with GCS FUSE support and Managed Prometheus.
    * Create a dedicated `g2-standard-48` Node Pool with Cluster Autoscaler enabled (min=1, max=3).
    * Create a GCS Bucket and upload Gemma 4 31B model weights.

2. **Kubernetes Resource Deployment (YAML)**
    * **Storage**: Configure StorageClass and PersistentVolumeClaim for GCS FUSE mount.
    * **Deployment**: Write the vLLM Deployment with L4 GPU resource limits and startup args (`TP=4`, `prefix-caching`).
    * **Networking**: Deploy GKE Inference Gateway CRDs (`InferencePool`, `InferenceObjective`) and configure Gateway API routing.
    * **Autoscaling**: Configure `PodMonitor` (scrape metrics) and `HorizontalPodAutoscaler` (scale on waiting queue).

3. **Security & Verification**
    * Configure IAM Workload Identity so vLLM Pods have read access to GCS.
    * Run end-to-end API call tests via the ILB from the internal network (OpenAI-compatible format).
    * Run load tests (e.g., `hey` or `k6`) to verify HPA and Cluster Autoscaler trigger timing and correctness.
