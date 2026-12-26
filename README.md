# LPS / UFRJ — Caloba Cluster & Datacenter Umbrella Repository

Central umbrella repository for the **Signal Processing Lab (LPS — COPPE/Poli/EE, UFRJ)** HPC infrastructure (**Caloba Cluster**). It aggregates all **11 infrastructure, compute node, orchestration, and platform repositories** as **Git Submodules**, provides one-command multi-repo synchronization (`make pull`, `make push`, `make sync`), and serves as the single entry point to the cluster documentation.

---

## Quick Start

```bash
# 1. Clone the umbrella repo together with all 11 submodules
git clone --recurse-submodules https://github.com/lps-ufrj-br/datacenter.git
cd datacenter

# 2. Ensure all submodules are initialized and attached to 'main' (no detached HEAD)
make init

# 3. Inspect status across datacenter + all 11 submodules
make status
```

---

## Repository Map (Git Submodules)

### Core Infrastructure Services (`services/`)

| Submodule | Hostname & IP | Target OS | Responsibility & Documentation |
| :--- | :--- | :--- | :--- |
| **`services/domain`** | `ns.lps.ufrj.br` (`146.164.147.2`) | Debian 13 | Authoritative BIND9 DNS server (`lps.ufrj.br` & reverse zones) + `domain-dns` CLI — [README](services/domain/README.md) |
| **`services/authenticator`** | `auth-server.lps.ufrj.br` (`146.164.147.3`) | Debian 13 | Central Identity: OpenLDAP + MIT Kerberos (`LPS.UFRJ.BR`) + `auth-user` CLI — [README](services/authenticator/README.md) |
| **`services/slurmcontrol`** | `slurm-server.lps.ufrj.br` (`146.164.147.4`) | Debian 13 | SLURM workload manager controller (`slurmctld`/`slurmdbd`) + `slurm-ctl` CLI — [README](services/slurmcontrol/README.md) |
| **`services/openvpn`** | `vpn-server.lps.ufrj.br` (`146.164.147.6`) | Debian 13 | Docker OpenVPN gateway + FastAPI REST API + `openvpn_api` SDK / `vpn-user` CLI — [README](services/openvpn/README.md) · [Server](services/openvpn/server/README.md) · [API/CLI](services/openvpn/api/README.md) |
| **`services/bastion`** | `login-server.lps.ufrj.br` (`146.164.147.41`) | Debian 13 | Public SSH Jump/Bastion gateway with opt-in 2FA (`set2fa`) & Python restrictions — [README](services/bastion/README.md) |
| **`services/gitrunner`** | `runner-server.lps.ufrj.br` (`146.164.147.44`) | Debian 13 | CPU/Docker GitHub Actions self-hosted runner host + `runner-ctl` CLI — [README](services/gitrunner/README.md) |

### Compute Nodes & Workstations (`nodes/`)

| Submodule | Scope | Responsibility & Documentation |
| :--- | :--- | :--- |
| **`nodes/hostnode`** | `caloba-v01..v16` (`10.1.1.101–116`) | Physical Proxmox / KVM hypervisors, IOMMU & VFIO GPU passthrough — [README](nodes/hostnode/README.md) |
| **`nodes/worknode`** | `caloba10+` (`10.1.1.10+`) | Caloba SLURM compute VMs/nodes (`slurmd`, `pam_slurm_adopt`, NFS, Kerberos/LDAP) — [README](nodes/worknode/README.md) |
| **`nodes/workstation`** | Lab Desktops | Standardized LPS research workstations — [README](nodes/workstation/README.md) |

### Orchestration, APIs & Web Platforms (`apps/`)

| Submodule | Responsibility & Documentation |
| :--- | :--- |
| **`apps/datacenter_api`** | Cluster orchestration CLI (`play`), Ansible playbooks, identity/VPN provisioning & SMTP notifications — [README](apps/datacenter_api/README.md) · [How-To Guides](apps/datacenter_api/docs/Infrastructure.md) |
| **`apps/membership`** | GLANCE-inspired web portal & PostgreSQL SSOT (Members, Titles, Projects, Scholarships/Billing, HPC/VPN, Publications & Communications) — [README](apps/membership/README.md) · [Context & SPECs](apps/membership/context/README.md) |

---

## Cluster Documentation (`docs/`)

| Document | Contents |
| :--- | :--- |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Overall LPS/Caloba topology, dual-network architecture (`146.164.147.0/24` & `10.1.1.0/24`), storage, and service interactions |
| [`docs/INVENTORY.md`](docs/INVENTORY.md) | Consolidated server inventory, IPs, ports, administrative CLIs, and links to module docs |
| [`docs/RUNBOOK.md`](docs/RUNBOOK.md) | Bare-metal bootstrap order, Day-2 operations, and links to operational how-to guides |
| [`docs/WORKFLOW.md`](docs/WORKFLOW.md) | Multi-repo Git Submodule guide (`make init`, `make status`, `make pull`, `make push`, `make sync`) |

---

## Multi-Repository Operations (`Makefile`)

```bash
make init                              # Initialize all 11 submodules on 'main'
make status                            # Status table for datacenter + all 11 submodules
make pull                              # Pull datacenter + all submodules safely (--rebase)
make push                              # Push committed submodules first, then sync & push datacenter pointers
make push MSG="chore: update configs"  # Auto-commit dirty submodules + push all + sync datacenter
make push DRY_RUN=1                    # Preview push actions without changing remotes
make sync                              # Full cycle: pull all + sync & push pointers
make exec CMD="git log -1 --oneline"   # Run a command across all 11 submodules
```

See [`docs/WORKFLOW.md`](docs/WORKFLOW.md) for detailed rules and conflict-recovery procedures.
