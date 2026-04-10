# Roadmap: GKE vLLM Inference Architecture

## Phase 1: Infrastructure & Core Deployment (Completed)

- [x] Write architecture design document (`plan.md` / `docs/ARCHITECTURE.md`)
- [x] Create Terraform configuration (`terraform/`): GKE Standard, L4 GPU Node Pool, GCS Bucket, Workload Identity
- [x] Write vLLM Deployment YAML (`k8s/01-vllm-deployment.yaml`): GCS FUSE integration, GPU configuration
- [x] Write GKE Inference Gateway YAML (`k8s/02-inference-gateway.yaml`): `InferencePool`, `InferenceModel`, `Gateway`, `HTTPRoute`
- [x] Write build and end-to-end test guide (`BUILD_TEST_GUIDE.md` / `docs/BUILD_AND_TEST_GUIDE.md`)
- [x] Add CI pipeline for Terraform validation and YAML linting
- [x] Split Terraform into modules (`storage`, `gke`, `iam`)

## Phase 2: Autoscaling — To Be Implemented

- [ ] **Set up Google Managed Prometheus (GMP)**
  - Deploy a `PodMonitor` CRD to periodically scrape vLLM's `/metrics` endpoint.
- [ ] **Deploy Custom Metrics Stackdriver Adapter**
  - Expose vLLM metrics collected by GMP (e.g., `vllm:num_requests_waiting`) to the Kubernetes Custom Metrics API.
- [ ] **Write HorizontalPodAutoscaler (HPA) YAML**
  - Set scaling threshold based on the average of the vLLM waiting queue (`vllm:num_requests_waiting`).
  - Configure `minReplicas: 1`, `maxReplicas: 3` (aligned with Node Pool max).
- [ ] **Load Testing & Verification**
  - Use a load testing tool (e.g., `hey` or `k6`) to simulate 100 concurrent users.
  - Verify that HPA triggers correctly and that the Cluster Autoscaler provisions new `g2-standard-48` nodes and starts new Pods.

## Phase 3: Enterprise API Management (Optional) — To Be Implemented

- [ ] **Evaluate and integrate LiteLLM**
  - Use as an L7 application gateway to handle internal API key authentication, token billing, and rate limiting.
  - Configure Semantic Caching (with Redis) to intercept duplicate queries and reduce GPU traffic.
