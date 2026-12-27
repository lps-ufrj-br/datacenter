# Cluster Operations & Bootstrap Runbook (`RUNBOOK.md`)

Operational guide for provisioning the **LPS / Caloba Cluster** from scratch in the correct dependency order, Day-2 administration shortcuts, and direct links to all user and admin how-to guides.

---

## 1. Recommended Bootstrap Order (From Scratch)

Each service depends on the ones above it — follow this sequence when rebuilding the cluster (for already-running production servers, use **`sudo make update`** instead of `make install` to preserve live databases, zones, and PKI!):

| Order | Service / Layer | Submodule | Fresh Install | Safe Production Upgrade |
| :---: | :--- | :--- | :--- | :--- |
| **1** | **DNS Server (`ns.lps.ufrj.br`)** | [`services/domain`](../services/domain/README.md) | `sudo make install` | `sudo make update` |
| **2** | **Identity (`auth-server`: OpenLDAP + Kerberos)** | [`services/authenticator`](../services/authenticator/README.md) | `sudo make install` | `sudo make update` |
| **3** | **SLURM Controller (`slurm-server`)** | [`services/slurmcontrol`](../services/slurmcontrol/README.md) | `sudo make install` | — |
| **4** | **OpenVPN & REST API (`vpn-server`)** | [`services/openvpn`](../services/openvpn/README.md) | `sudo make install` | `sudo make update` |
| **5** | **Bastion / Login Gateway (`login.lps.ufrj.br`)** | [`services/bastion`](../services/bastion/README.md) | `sudo make install` | — |
| **6** | **Physical Hypervisors (`caloba-v01..v20`)** | [`nodes/hostnode`](../nodes/hostnode/README.md) | `apt-get install -y make git && make install` | — |
| **7** | **Compute Nodes (`caloba10+`)** | [`nodes/worknode`](../nodes/worknode/README.md) | See [worknode README](../nodes/worknode/README.md) | — |
| **8** | **GitHub Actions Runner (`runner-server`)** | [`services/gitrunner`](../services/gitrunner/README.md) | `sudo make install` | — |
| **9** | **Orchestration & Portal** | [`apps/datacenter_api`](../apps/datacenter_api/README.md) · [`apps/membership`](../apps/membership/README.md) | `pip install -e apps/datacenter_api` | — |

---

## 2. Day-2 Administration Cheat Sheet

### DNS & IPAM (`ns.lps.ufrj.br` — `domain-dns` → `:8082`)
```bash
sudo domain-dns health
sudo domain-dns ipam 146.164.147.0/24
sudo domain-dns add worknode12 146.164.147.112 --stage
sudo domain-dns changes && sudo domain-dns commit -m "Add worknode12"
sudo domain-dns audit
```

### Identity & VPN (`auth-server` `:8081` / `vpn-server` `:8080` / `play`)
```bash
# On auth-server (OpenLDAP + Kerberos via lps-auth-api)
sudo auth-user health
sudo auth-user list
sudo auth-user create maria.silva --first-name Maria --last-name Silva --group lps
sudo auth-user reset-password maria.silva

# On vpn-server (CLI -> REST -> OpenVPN)
vpn-user health
vpn-user create maria.silva -d ./ovpn-out
vpn-user recreate maria.silva -d ./ovpn-out
vpn-backup dump

# Unified orchestration via datacenter_api (`play`)
play user list
play tools sync --all
```

### SLURM Workload Manager (`slurm-server`)
```bash
slurm-ctl status
slurm-ctl nodes
slurm-ctl jobs
sudo slurm-ctl undrain caloba11
sudo slurm-ctl sync-config
```

### GitHub Actions Runners (`runner-server`)
```bash
runner-ctl list
sudo runner-ctl add lorenzetti --url https://github.com/lps-ufrj-br/lorenzetti --token "$GH_TOKEN"
sudo runner-ctl logs lorenzetti -n 100 -f
sudo runner-ctl prune-docker --hours 168
```

---

## 3. Operational & User How-To Guides (`docs/guides/`)

### Researcher & Cluster User Guides (`docs/guides/users/`)
- [How to Use SLURM](guides/users/how-to-use-slurm.md) — Partitions, interactive sessions, and job monitoring
- [How to Use `sbatch`](guides/users/how-to-use-sbatch.md) — Batch job submission scripts and resource directives
- [How to Use Singularity](guides/users/how-to-use-singularity.md) — Running containerized CPU/GPU workloads on Caloba
- [How to Build a Singularity Image](guides/users/how-to-build-singularity-image.md) — Writing and compiling Apptainer/Singularity definition files

### Sysadmin & Bare-Metal Guides (`docs/guides/admin/`)
- [How to Create a New User Account](guides/admin/how-to-create-account.md) — Atomic `auth-user` / `vpn-user` provisioning + legacy LAM/kadmin fallback
- [How to Create a Bootable Pendrive](guides/admin/how-to-create-bootable-pendrive.md) — Bootable installation media on Linux & macOS
- [How to Install Debian](guides/admin/how-to-install-debian.md) — Base Debian OS setup for cluster nodes and VMs
- [How to Install Proxmox VE](guides/admin/how-to-install-proxmox.md) — Hypervisor installation, Corosync cluster setup & GPU passthrough
- [How to Fix MSI Network Board](guides/admin/how-to-fix-network-board-msi.md) — Onboard NIC driver & kernel fix for MSI motherboards
