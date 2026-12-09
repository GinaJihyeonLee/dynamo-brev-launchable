# Dynamo on Brev

Hands-on labs for deploying [NVIDIA Dynamo](https://github.com/ai-dynamo/dynamo) (v0.8.0) on a single-node
Kubernetes cluster, packaged as a [Brev Launchable](https://docs.nvidia.com/brev/concepts/launchables).
Everything runs on one GPU instance: MicroK8s, the NVIDIA GPU Operator, Prometheus/Grafana, the Dynamo
platform, and three Jupyter guides.

| Lab | Notebook | What you do | Time |
|---|---|---|---|
| 1 | [`01-dynamo-deployment-guide.ipynb`](01-dynamo-deployment-guide.ipynb) | Deploy a **disaggregated** vLLM model (prefill + decode on 2 GPUs), test the OpenAI API, benchmark with AI-Perf | ~90 min |
| 2 | [`02-monitoring-and-observability.ipynb`](02-monitoring-and-observability.ipynb) | Scrape Dynamo/etcd metrics with Prometheus, import the Grafana dashboard, add an alert rule | ~20 min |
| 3 | [`03-kv-aware-routing.ipynb`](03-kv-aware-routing.ipynb) | Deploy 2 data-parallel workers with a **KV-aware router** and watch cache-aware routing decisions | ~60 min |

Run them in order. **Lab 3 deletes the Lab 1 deployment** to free the GPUs (the node has 2).
Each guide is also available as Markdown (`.md`, kept in sync with Jupytext).

## Requirements

- **2 NVIDIA GPUs** on one node (validated: 2× L40S, Ubuntu 22.04, kernel 5.15, host driver 565.57.01)
- An **NGC API key** ([ngc.nvidia.com](https://ngc.nvidia.com/) → Setup → Generate API Key) and a
  **Hugging Face read token** ([huggingface.co/settings/tokens](https://huggingface.co/settings/tokens)).
  Lab 1 asks for them with a masked prompt (`getpass`) – never commit them or put them in launch parameters.

## Create the Launchable

Brev reads the launchable configuration from the Console, **not from files in this repo**; the repo only supplies
the code and the setup script. Use these settings ([Brev docs: Launchables](https://docs.nvidia.com/brev/concepts/launchables)):

| Console section | Setting |
|---|---|
| **Code source** | *Git repository* → `https://github.com/GinaJihyeonLee/dynamo-brev-launchable` (**must be public**). Optionally set the notebook to open: `01-dynamo-deployment-guide.ipynb`. |
| **Runtime** | **VM Mode** with *Install Jupyter on the host* enabled. (`oneshot.sh` installs MicroK8s itself, so do not use the Single-node Kubernetes (Beta) mode.) |
| **Setup script** | `curl -fsSL https://raw.githubusercontent.com/GinaJihyeonLee/dynamo-brev-launchable/main/oneshot.sh \| bash` |
| **Compute** | A node with **2 GPUs** (see Requirements) and enough disk for the model cache (`/data/huggingface-cache`) |
| **Secure Link** | name `grafana` → port **30080** (Grafana; anonymous Viewer access) |
| **TCP ports** (optional) | **30100** (Lab 1 frontend), **30200** (Lab 3 frontend) – restrict to *your IP* |
| **Launch parameters** | none needed. Don't add the NGC/HF tokens as parameter defaults. |

Notes from the Brev docs that shape `oneshot.sh`:

- The setup script runs **once**; Brev does **not** re-run it when the VM restarts. `oneshot.sh` is idempotent –
  just run it again by hand after a restart or a failed first run.
- Values from setup are not inherited by later SSH sessions, so the script persists the Dynamo variables
  (`RELEASE_VERSION`, `NAMESPACE`, `CACHE_PATH`) in `~/.bashrc`.
- The Launchable **name cannot be changed** after creation.

## What `oneshot.sh` does

Idempotent. Each step checks before acting and validates its result.

1. Install MicroK8s (repairing the invalid `disabled_plugins = ["cri"]` containerd entry if Brev wrote it)
2. Enable the `dns` and `nvidia` (GPU Operator) add-ons
3. **Step 2b – GPU toolkit fix** (toolkit v1.18.2, CDI off, legacy runtime mode) so `nvidia.com/gpu` is advertised –
   see [docs/GPU-TROUBLESHOOTING.md](docs/GPU-TROUBLESHOOTING.md)
4. kubeconfig, Dynamo env vars, HF cache dir, standalone `kubectl`/`helm`/`k9s`/`uv`
5. local-path storage, kube-prometheus-stack (Prometheus + Grafana), dashboard ConfigMaps, Grafana port-forward
   service on port 30080

Re-apply only the GPU fix: `./oneshot.sh --gpu-fix-only`.

## Quick start (after the instance is up)

1. Open JupyterLab and run `01-dynamo-deployment-guide.ipynb` (then 02, 03).
2. Grafana: use the Secure Link `grafana` (or `http://<node-ip>:31080` directly).

If a notebook cell prints `Insufficient nvidia.com/gpu` or the model list is empty, see
[docs/GPU-TROUBLESHOOTING.md](docs/GPU-TROUBLESHOOTING.md).

## Repository layout

```text
dynamo-brev-launchable/
├── oneshot.sh                                # Launchable setup script (idempotent), incl. the GPU fix
├── 01-dynamo-deployment-guide.{ipynb,md}     # Lab 1
├── 02-monitoring-and-observability.{ipynb,md}# Lab 2
├── 03-kv-aware-routing.{ipynb,md}            # Lab 3
├── docs/GPU-TROUBLESHOOTING.md               # GPU detection problem, cause, fix
└── resources/
    ├── run-benchmark.sh                      # AI-Perf wrapper (baseline / high / rate)
    ├── dynamo-inference-dashboard.json       # Grafana dashboard imported in Lab 2
    ├── nats-overview-dashboard.json          # NATS dashboard (not referenced by the guides)
    ├── disagg_router.yaml                    # example of the manifest Lab 1 generates
    ├── sync-notebooks.sh                     # keep .ipynb and .md in sync (Jupytext)
    └── DEVELOPMENT.md                        # how to edit the guides, conventions
```

## Validation status

- Notebooks 01-03 were executed cell by cell on a live 2× L40S instance (Dynamo 0.8.0, vLLM runtime 0.8.0):
  API tests, benchmarks (baseline / high / rate: 0 % errors), Prometheus scraping + Grafana dashboard, NATS,
  KV-aware routing.
- The GPU fix was verified by reproducing the failure on that instance and letting `oneshot.sh --gpu-fix-only`
  recover it (details in [docs/GPU-TROUBLESHOOTING.md](docs/GPU-TROUBLESHOOTING.md)).
- **Not yet verified:** a complete `oneshot.sh` run on a brand-new Brev instance, and the Brev Secure Link
  host name pattern used by Lab 2 (`grafana-<id>.apps.run.brev.nvidia.com`) – check the URL Brev shows for the
  link and adjust `GRAFANA_URL` in Lab 2 if it differs.

## License

Licensed under the [Apache License 2.0](LICENSE) (the same license as NVIDIA Dynamo). Copyright 2026 GinaJihyeonLee.
NVIDIA Dynamo, the container images and the models used in the guides are subject to their own licenses and terms.
