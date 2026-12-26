# Cluster Inventory & Service Directory (`INVENTORY.md`)

Consolidated reference of hosts, IP addresses, exposed ports, local administrative CLIs, and links to each submodule's documentation.

---

## 1. Core Infrastructure Servers (`146.164.147.0/24`)

| Hostname | IP Address | Submodule | Key Services / Ports | Installed CLI | Docs |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `gw.lps.ufrj.br` | `146.164.147.1` | *(network hardware)* | MikroTik Gateway / Router | — | — |
| `ns.lps.ufrj.br` | `146.164.147.2` | `services/domain` | BIND9 DNS (`53/udp,tcp`) | `domain-dns` | [README](../services/domain/README.md) |
| `auth-server.lps.ufrj.br` | `146.164.147.3` | `services/authenticator` | OpenLDAP (`389/636`), MIT Kerberos (`88/464`) | `auth-user` | [README](../services/authenticator/README.md) |
| `slurm-server.lps.ufrj.br` | `146.164.147.4` | `services/slurmcontrol` | `slurmctld` (`6817`), `slurmdbd` (`6819`), Munge | `slurm-ctl` | [README](../services/slurmcontrol/README.md) |
| `vpn-server.lps.ufrj.br` | `146.164.147.6` | `services/openvpn` | OpenVPN (`3000/udp`), FastAPI REST (`127.0.0.1:8080`, LAN UFW `146.164.147.0/24`) | `vpn-user`, `vpn-backup` | [README](../services/openvpn/README.md) · [Server](../services/openvpn/server/README.md) · [API](../services/openvpn/api/README.md) |
| `login-server.lps.ufrj.br` | `146.164.147.41` | `services/bastion` | OpenSSH (`22/tcp`) + Opt-in PAM 2FA | `set2fa` | [README](../services/bastion/README.md) |
| `runner-server.lps.ufrj.br` | `146.164.147.44` | `services/gitrunner` | Docker CE + GitHub Actions Self-Hosted Runners (outbound HTTPS only) | `runner-ctl` | [README](../services/gitrunner/README.md) |
| `service01..03.lps.ufrj.br` | `146.164.147.101–103` | *(Proxmox service hosts)* | Proxmox VE hosting core service VMs | — | [How to install Proxmox](../apps/datacenter_api/docs/How_to_install_Proxmox.md) |

---

## 2. Compute Hypervisors, Worker Nodes & Workstations (`10.1.1.0/24`)

| Group | Hosts / IPs | Submodule | Notes | Docs |
| :--- | :--- | :--- | :--- | :--- |
| **GPU Hypervisors** | `caloba-v01..v06` (`10.1.1.101–106`) | `nodes/hostnode` | Physical Proxmox/KVM hosts with IOMMU + VFIO GPU passthrough | [README](../nodes/hostnode/README.md) |
| **CPU / Large Hypervisors** | `caloba-v13..v16` (`10.1.1.113–116`) | `nodes/hostnode` | Physical CPU compute hypervisors | [README](../nodes/hostnode/README.md) |
| **SLURM Compute Nodes** | `caloba10+` (`10.1.1.10+`) | `nodes/worknode` | Worker VMs running `slurmd`, cgroups (`PrologFlags=Contain`), `pam_slurm_adopt` | [README](../nodes/worknode/README.md) |
| **Lab Workstations** | Lab desktops | `nodes/workstation` | Standardized Debian research workstations | [README](../nodes/workstation/README.md) |

---

## 3. Orchestration & Application Repositories (`apps/`)

| Submodule | Primary Interface | Role | Docs |
| :--- | :--- | :--- | :--- |
| `apps/datacenter_api` | `play` CLI (Typer + Ansible) | Cluster-wide Ansible orchestration, unified user/VPN provisioning, repo tool sync, SMTP welcome emails | [README](../apps/datacenter_api/README.md) · [Proposta](../apps/datacenter_api/PROPOSTA_PLAY.md) |
| `apps/membership` | FastAPI + PostgreSQL 16 + Plotly Dash + `lps-member` CLI | GLANCE-inspired SSOT for Members, Custom Titles, Multi-Source Projects, Scholarships/CLT & Billing, HPC/VPN accounts, Publications/Theses, and Communications | [README](../apps/membership/README.md) · [Context Index](../apps/membership/context/README.md) |

---

## 4. Authoritative Source Files

- **BIND9 Forward & Reverse Zones:** `services/domain/files/bind/zones/db.lps.ufrj.br` and `db.147.164.146`
- **Ansible Inventory:** `apps/datacenter_api/data/hosts`
- **SLURM Configuration:** `services/slurmcontrol/files/slurm/slurm.conf` and `apps/datacenter_api/data/slurm.yaml`
