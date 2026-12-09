# GPU not detected (`nvidia.com/gpu` missing / worker pods Pending)

## Symptom

```text
$ kubectl get nodes -o custom-columns=NAME:.metadata.name,GPUs:.status.capacity.nvidia\\.com/gpu
NAME             GPUs
brev-xxxxxxxx    <none>

$ kubectl get events -n dynamo | grep FailedScheduling
... 0/1 nodes are available: 1 Insufficient nvidia.com/gpu.

$ kubectl get pods -n gpu-operator-resources
nvidia-container-toolkit-daemonset-...   0/1   CrashLoopBackOff
nvidia-device-plugin-daemonset-...       0/1   Init:0/1
nvidia-operator-validator-...            0/1   Init:0/4
```

`nvidia-smi` on the host still shows the GPUs – the problem is in the Kubernetes GPU stack, not the driver.

## Cause

Seen on Brev instances with 2× NVIDIA L40S, host driver `565.57.01`, GPU Operator `v25.10.0`
(installed by `microk8s enable nvidia`):

1. **`nvidia-container-toolkit` v1.18.0 and v1.18.2 (with CDI enabled) crash with `SIGSEGV`** in `nvSandboxUtilsShutdown()`
   (library `libnvidia-sandboxutils`) while generating the CDI spec. The toolkit pod crash-loops, so the device
   plugin and validator never start and the node never advertises `nvidia.com/gpu`.
2. v1.18.x **auto-selects the `jit-cdi` runtime mode**, which runs the same code path and makes
   `nvidia-container-runtime` exit with status 2 when a container starts.
3. A CDI spec left behind by a crashed/older toolkit (`/var/run/cdi/management.nvidia.com-gpu.yaml`) uses a hook
   format the new hook rejects (`invalid symlink specification --link`).
4. containerd reads the nvidia runtime drop-in (`/etc/containerd/conf.d/99-nvidia.toml`) only at start-up.

## Fix (what `oneshot.sh` applies)

`oneshot.sh` runs this automatically as **Step 2b**, right after `microk8s enable nvidia`. To (re)apply it by hand:

```bash
./oneshot.sh --gpu-fix-only
```

It is idempotent: if the ClusterPolicy is already patched and the node advertises GPUs, it does nothing.
Otherwise it:

1. patches the `cluster-policy` ClusterPolicy: `toolkit.version=v1.18.2`, `cdi.enabled=false`, and
   `NVIDIA_CONTAINER_RUNTIME_MODE=legacy` (keeping the existing `CONTAINERD_*` toolkit env),
2. removes the stale CDI spec,
3. waits for the new toolkit pod, then restarts `snap.microk8s.daemon-containerd`,
4. recreates the validator / device-plugin / dcgm / feature-discovery pods,
5. waits until the node advertises `nvidia.com/gpu` (fails with diagnostics if it does not).

Override the toolkit version with `TOOLKIT_VERSION=v1.18.x ./oneshot.sh --gpu-fix-only`.

Equivalent manual commands:

```bash
kubectl patch clusterpolicy cluster-policy --type merge -p '{"spec":{
  "toolkit":{"version":"v1.18.2","env":[
    {"name":"CONTAINERD_CONFIG","value":"/var/snap/microk8s/current/args/containerd-template.toml"},
    {"name":"CONTAINERD_SOCKET","value":"/var/snap/microk8s/common/run/containerd.sock"},
    {"name":"CONTAINERD_SET_AS_DEFAULT","value":"1"},
    {"name":"RUNTIME_CONFIG_SOURCE","value":"file=/var/snap/microk8s/current/args/containerd.toml"},
    {"name":"NVIDIA_CONTAINER_RUNTIME_MODE","value":"legacy"}]},
  "cdi":{"enabled":false,"default":false}}}'
sudo rm -f /var/run/cdi/management.nvidia.com-gpu.yaml
# wait until the toolkit pod is Running, then:
sudo systemctl restart snap.microk8s.daemon-containerd
kubectl delete pod -n gpu-operator-resources -l 'app in (nvidia-operator-validator,nvidia-device-plugin-daemonset,nvidia-dcgm-exporter,gpu-feature-discovery)'
kubectl get nodes -o custom-columns=NAME:.metadata.name,GPUs:.status.allocatable.nvidia\\.com/gpu
```

## Do NOT

- **Downgrade the toolkit to v1.17.x.** It ignores `RUNTIME_CONFIG_SOURCE=file=...` and overwrites
  `/var/snap/microk8s/current/args/containerd-template.toml` with a dump of the merged containerd config
  (including Docker's `disabled_plugins = ["cri"]` and `imports`). containerd then fails to start
  (`invalid disabled plugin URI "cri"`) and the node goes `NotReady`.
  If that already happened, restore the original template and restart containerd:

  ```bash
  sudo cp /snap/microk8s/current/default-args/containerd-template.toml \
          /var/snap/microk8s/current/args/containerd-template.toml
  sudo snap restart microk8s.daemon-containerd
  ```
  then re-run `./oneshot.sh --gpu-fix-only`.

## Verified

The fix was verified on a live instance (Ubuntu 22.04, kernel 5.15, 2× L40S, driver 565.57.01) by
reproducing the failing state (toolkit v1.18.0, CDI on, no runtime mode): the script recovered the node in
~25 s (`nvidia.com/gpu: 2`, all GPU Operator pods Running, vLLM workers keep serving). It has **not** been run
on a brand-new instance from `microk8s enable nvidia` onwards, and other drivers/GPU types are untested - on
those the fix is harmless (legacy mode is the long-standing default) but may be unnecessary.
