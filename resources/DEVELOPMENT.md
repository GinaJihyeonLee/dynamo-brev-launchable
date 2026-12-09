# Editing the guides

Each guide exists as a pair, kept in sync with [Jupytext](https://jupytext.readthedocs.io/):

| Guide | Notebook | Markdown |
|---|---|---|
| Lab 1 – Deployment | `01-dynamo-deployment-guide.ipynb` | `01-dynamo-deployment-guide.md` |
| Lab 2 – Monitoring | `02-monitoring-and-observability.ipynb` | `02-monitoring-and-observability.md` |
| Lab 3 – KV-aware routing | `03-kv-aware-routing.ipynb` | `03-kv-aware-routing.md` |

The `.md` files are the readable/diff-friendly form (bash cells are ` ```bash ` fences and become
`%%bash` cells in the notebook). Edit either one, then sync:

```bash
pip install jupytext
./resources/sync-notebooks.sh            # all guides
./resources/sync-notebooks.sh 01-dynamo-deployment-guide.md
```

Keep the notebooks free of outputs before committing (`pip install nbstripout && nbstripout --install`,
or clear outputs in Jupyter).

## Conventions the guides rely on

- Every `%%bash` cell is a **separate shell**: variables from one cell are not visible in the next.
  Re-derive what you need (`NODE_IP`, `NAMESPACE`, ...) inside each cell.
- Use `${NAMESPACE:-dynamo}`-style defaults, and pin `RELEASE_VERSION=0.8.0` (it must match the Helm chart).
- Make cells **idempotent** (`kubectl apply`, `helm upgrade --install`) and make them **fail loudly** – a cell
  that prints a success message after an error is a bug.
- Dynamo pods are selected with `nvidia.com/dynamo-component=<Frontend|VllmPrefillWorker|...>`
  (not `component=`). The operator logs are `-l control-plane=controller-manager -c manager`.

## Benchmarks

```bash
cd ~/dynamo-brev-launchable/resources
./run-benchmark.sh baseline   # concurrency 1, 100 requests
./run-benchmark.sh high       # concurrency 4, 200 requests
./run-benchmark.sh rate       # 10 req/s, 200 requests
```

Results are written to `resources/artifacts/` (git-ignored). Requires `pip install aiperf`.

## Files

- `run-benchmark.sh` – aiperf wrapper (targets the Lab 1 frontend on NodePort 30100)
- `dynamo-inference-dashboard.json` – Grafana dashboard imported in Lab 2
- `nats-overview-dashboard.json` – Grafana dashboard for NATS metrics (not referenced by the guides or `oneshot.sh`; import manually if you run a NATS exporter)
- `disagg_router.yaml` – example of the manifest Lab 1 generates (for reference; the notebook creates its own)
