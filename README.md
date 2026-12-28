[![pages](https://github.com/lps-ufrj-br/datacenter/actions/workflows/pages.yml/badge.svg)](https://github.com/lps-ufrj-br/datacenter/actions/workflows/pages.yml)

# LPS / UFRJ — Caloba Cluster & Datacenter Umbrella Repository

Central umbrella repository for the **Signal Processing Lab (LPS — COPPE/Poli/EE, UFRJ)** HPC infrastructure (**Caloba Cluster**). It aggregates all **11 infrastructure, compute node, orchestration, and platform repositories** as **Git Submodules**, provides one-command multi-repo synchronization (`make pull`, `make push`, `make sync`), and hosts the centralized cluster documentation and how-to guides.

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
| **`services/domain`** | `ns.lps.ufrj.br` (`146.164.147.2`) | Debian 13 | Authoritative BIND9 DNS + transactional FastAPI REST (`:8082`) + `lps-domain-api` / `domain-dns` — [README](services/domain/README.md) · [SPEC](services/domain/SPEC_APP.md) |
| **`services/authenticator`** | `auth-server.lps.ufrj.br` (`146.164.147.3`) | Debian 13 | Central Identity: OpenLDAP + MIT Kerberos + FastAPI REST (`:8081`) + `lps-auth-api` / `auth-user` — [README](services/authenticator/README.md) · [Server](services/authenticator/server/README.md) · [API/CLI](services/authenticator/api/README.md) |
| **`services/slurmcontrol`** | `slurm-server.lps.ufrj.br` (`146.164.147.4`) | Debian 13 | SLURM workload manager controller (`slurmctld`/`slurmdbd`) + `slurm-ctl` CLI — [README](services/slurmcontrol/README.md) |
| **`services/openvpn`** | `vpn-server.lps.ufrj.br` (`146.164.147.6`) | Debian 13 | Docker OpenVPN gateway + FastAPI REST (`:8080`) + `lps-openvpn-api` / `vpn-user` — [README](services/openvpn/README.md) · [Server](services/openvpn/server/README.md) · [API/CLI](services/openvpn/api/README.md) |
| **`services/bastion`** | `login.lps.ufrj.br` (`146.164.147.41`) | Debian 13 | Public SSH Jump/Bastion gateway with opt-in 2FA (`set2fa`) & Python restrictions — [README](services/bastion/README.md) |
| **`services/gitrunner`** | `runner-server.lps.ufrj.br` (`146.164.147.44`) | Debian 13 | CPU/Docker GitHub Actions self-hosted runner host + `runner-ctl` CLI — [README](services/gitrunner/README.md) |

### Compute Nodes & Workstations (`nodes/`)

| Submodule | Scope | Responsibility & Documentation |
| :--- | :--- | :--- |
| **`nodes/hostnode`** | `caloba-v01..v20` (`10.1.1.101–120`) | Physical Proxmox / KVM hypervisors, IOMMU & VFIO GPU passthrough — [README](nodes/hostnode/README.md) |
| **`nodes/worknode`** | `caloba10+` (`10.1.1.10+`) | Caloba SLURM compute VMs/nodes (`slurmd`, `pam_slurm_adopt`, NFS, Kerberos/LDAP) — [README](nodes/worknode/README.md) |
| **`nodes/workstation`** | `bancada01..12` | Standardized LPS research workstations — [README](nodes/workstation/README.md) |

### Orchestration, APIs & Web Platforms (`apps/`)

| Submodule | Responsibility & Documentation |
| :--- | :--- |
| **`apps/datacenter_api`** | Cluster orchestration CLI (`play`), Proxmox VE API automation, Ansible playbooks & stress scripts — [README](apps/datacenter_api/README.md) |
| **`apps/membership`** | GLANCE-inspired web portal & PostgreSQL SSOT (Members, Titles, Projects, Scholarships/Billing, HPC/VPN, **Admin DNS/IPAM**, Publications & Communications) — [README](apps/membership/README.md) · [Context & SPECs](apps/membership/context/README.md) |

---

## Cluster Documentation (`docs/`)

### Core Reference
| Document | Contents |
| :--- | :--- |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Overall LPS/Caloba topology, dual-network architecture (`146.164.147.0/24` & `10.1.1.0/24`), headless REST APIs & storage |
| [`docs/INVENTORY.md`](docs/INVENTORY.md) | Consolidated server inventory, Proxmox hypervisors (`caloba-v01..v20`), SLURM queues, NFS storages, IPs, ports & CLIs |
| [`docs/RUNBOOK.md`](docs/RUNBOOK.md) | Bare-metal bootstrap order, safe production upgrades (`make update`), and Day-2 cheat sheet |
| [`docs/SANDBOX.md`](docs/SANDBOX.md) | Local Docker Compose Mini-Caloba Sandbox specification (NFSv4, BIND9, LDAP/KRB5, OpenVPN, SLURM `slurm_build`, Compute Node & Bastion) |
| [`docs/WORKFLOW.md`](docs/WORKFLOW.md) | Multi-repo Git Submodule workflow + `server/` / `api/` Python SDK standard |

### User Guides (`docs/guides/users/`)
- [How to Use SLURM](docs/guides/users/how-to-use-slurm.md) · [How to Use `sbatch`](docs/guides/users/how-to-use-sbatch.md)
- [How to Use Singularity](docs/guides/users/how-to-use-singularity.md) · [How to Build a Singularity Image](docs/guides/users/how-to-build-singularity-image.md)

### Sysadmin Guides (`docs/guides/admin/`)
- [How to Create a New User Account](docs/guides/admin/how-to-create-account.md)
- [How to Create a Bootable Pendrive](docs/guides/admin/how-to-create-bootable-pendrive.md) · [How to Install Debian](docs/guides/admin/how-to-install-debian.md)
- [How to Install Proxmox VE](docs/guides/admin/how-to-install-proxmox.md) · [How to Fix MSI Network Board](docs/guides/admin/how-to-fix-network-board-msi.md)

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
