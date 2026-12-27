# Cluster Inventory & Service Directory (`INVENTORY.md`)

Consolidated reference of all **LPS / Caloba** hosts, IP addresses, exposed ports, Proxmox VE hypervisors, SLURM partitions, NFS storage shares, administrative CLIs, and links to each submodule's documentation.

---

## 1. Network Subnets

| Network | Subnet / CIDR | Gateway | DNS Servers | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| **External / Institutional LAN** | `146.164.147.0/24` | `146.164.147.1` | `146.164.147.2`, `1.1.1.1`, `8.8.8.8` | Core infrastructure services, service hypervisors, lab workstations, DMZ |
| **Internal HPC & Storage** | `10.1.1.0/24` | `10.1.1.1` | `146.164.147.2`, `1.1.1.1`, `8.8.8.8` | Compute hypervisors (`caloba-v*`), SLURM worker VMs (`caloba*`), NFS storages |

---

## 2. Core Infrastructure Servers (`146.164.147.0/24`)

| Hostname | IP Address | Submodule | Key Services / Ports | Installed CLI | Docs |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `gw.lps.ufrj.br` | `146.164.147.1` | *(network hardware)* | MikroTik RouterOS Gateway (`80`, `443`, `8291`) | — | — |
| `ns.lps.ufrj.br` | `146.164.147.2` | `services/domain` | BIND9 DNS (`53/udp,tcp`), REST API `lps-domain-api` (`8082/tcp` LAN) | `domain-dns` | [README](../services/domain/README.md) |
| `auth-server.lps.ufrj.br` | `146.164.147.3` | `services/authenticator` | OpenLDAP (`389/636`), MIT Kerberos (`88/464`), REST API `lps-auth-api` (`8081/tcp` LAN) | `auth-user`, `auth-backup` | [README](../services/authenticator/README.md) |
| `slurm-server.lps.ufrj.br` | `146.164.147.4` | `services/slurmcontrol` | `slurmctld` (`6817`), `slurmdbd` (`6819`), Munge | `slurm-ctl` | [README](../services/slurmcontrol/README.md) |
| `cluster-server.lps.ufrj.br` | `146.164.147.5` | *(management VM)* | Cluster Data Center UI (`8443/tcp`) | — | — |
| `vpn-server.lps.ufrj.br` | `146.164.147.6` | `services/openvpn` | OpenVPN (`3000/udp`), Docker REST API (`8080/tcp` LAN) | `vpn-user`, `vpn-backup` | [README](../services/openvpn/README.md) · [Server](../services/openvpn/server/README.md) · [API](../services/openvpn/api/README.md) |
| `proxy-server.lps.ufrj.br` | `146.164.147.7` | *(reverse proxy VM)* | Nginx Proxy Manager (`80`, `443`, `8080`); CNAMEs: `www`, `pgadmin`, `indico`, `gitlab`, `rancher` | — | — |
| `www-server.lps.ufrj.br` | `146.164.147.8` | *(web VM)* | Web redirects (`80`, `81`) | — | — |
| `slurmweb-server.lps.ufrj.br` | `146.164.147.9` | *(web VM)* | Slurm-web dashboard (`5011` UI, `5012` Agent) | — | — |
| `login.lps.ufrj.br` | `146.164.147.41` | `services/bastion` | Public SSH Jump/Bastion (`22/tcp`) + Opt-in PAM 2FA | `set2fa` | [README](../services/bastion/README.md) |
| `rancher-server.lps.ufrj.br` | `146.164.147.43` | *(management VM)* | Rancher Container Platform (`80`, `443`) | — | — |
| `runner-server.lps.ufrj.br` | `146.164.147.44` | `services/gitrunner` | Docker CE + GitHub Actions Self-Hosted Runners (outbound HTTPS only) | `runner-ctl` | [README](../services/gitrunner/README.md) |
| `k8s-01.lps.ufrj.br` | `146.164.147.51` | *(Kubernetes node)* | Kubernetes (`6443`, `80`, `443`): OpenProject, DTSP, GDI | — | — |
| `service01..03.lps.ufrj.br` | `146.164.147.101–103` | *(Proxmox service hosts)* | Proxmox VE (`8006/tcp`) hosting core & external service VMs | — | [How to Install Proxmox](guides/admin/how-to-install-proxmox.md) |

---

## 3. Compute Hypervisors & SLURM Partitions (`10.1.1.0/24`)

### SLURM Queue Mapping
| Partition / Queue | Primary Hypervisor | Hypervisor Web UI | Compute Worker VMs |
| :--- | :--- | :--- | :--- |
| **`gpu`** | `caloba-v01..v07` | `https://10.1.1.101–107:8006/` | `caloba60` – `caloba99` (`10.1.1.60` – `.99`, NVIDIA GPU) |
| **`cpu`** | `caloba-v13..v15` | `https://10.1.1.113–115:8006/` | `caloba10` – `caloba21` (`10.1.1.10` – `.21`) |
| **`cpu-large`** | `caloba-v16..v20` | `https://10.1.1.116–120:8006/` | `caloba50` (`10.1.1.50`) |

### Physical Compute Hypervisors (`nodes/hostnode`)
| Hypervisors | IP Range | Primary Role | Docs |
| :--- | :--- | :--- | :--- |
| `caloba-v01` – `caloba-v07` | `10.1.1.101` – `10.1.1.107` | Proxmox VE GPU Queue Hosts (IOMMU + VFIO GPU passthrough) | [hostnode README](../nodes/hostnode/README.md) |
| `caloba-v08` – `caloba-v12` | `10.1.1.108` – `10.1.1.112` | Proxmox VE Compute Hosts | [hostnode README](../nodes/hostnode/README.md) |
| `caloba-v13` – `caloba-v15` | `10.1.1.113` – `10.1.1.115` | Proxmox VE CPU Queue Hosts (`caloba10–21`) | [hostnode README](../nodes/hostnode/README.md) |
| `caloba-v16` – `caloba-v20` | `10.1.1.116` – `10.1.1.120` | Proxmox VE CPU-Large Queue Hosts (`caloba50`) | [hostnode README](../nodes/hostnode/README.md) |
| Worker VMs (`caloba10+`) | `10.1.1.10+` | SLURM Worker VMs (`slurmd`, `pam_slurm_adopt`, NFS, Kerberos/LDAP) | [worknode README](../nodes/worknode/README.md) |

---

## 4. Network Storages (NFS — `10.1.1.202–205`)

| Host | IP Address | Ports | Exported Shares & Mount Targets |
| :--- | :--- | :--- | :--- |
| `storage01.lps.ufrj.br` | `10.1.1.202` | `5000`, `5001`, `2049` (NFS) | `/volume1/market_place` → `/mnt/market_place` (OpenVPN PKI, LDAP/KRB backups, SLURM build, NVIDIA drivers); `/volume1/homes` → `/home`; `/volume1/proxmox` |
| `storage02.lps.ufrj.br` | `10.1.1.203` | `5000`, `5001`, `2049` (NFS) | `/volume1/projects` (BRICS / research data); `/volume1/postgres_data` |
| `storage03.lps.ufrj.br` | `10.1.1.204` | `5000`, `5001`, `2049` (NFS) | `/shares/projects` → `/mnt/shared/storage03/projects` |
| `storage04.lps.ufrj.br` | `10.1.1.205` | `5000`, `5001`, `2049` (NFS) | Auxiliary NAS storage |

---

## 5. Lab Workstations, Peripherals & DHCP (`146.164.147.0/24`)

- **Fixed Workstations (`nodes/workstation`):** `bancada01` – `bancada12` (`146.164.147.201` – `.212`) — [workstation README](../nodes/workstation/README.md)
- **Dynamic DHCP Pool:** `dyn-01` – `dyn-20` (`146.164.147.235` – `.254`)
- **Printers & Peripherals:** `printer01..03` (`146.164.147.12–14`), `lps1-wlan` (`.65`), `hp4200dtn` (`.66`), `fingerprint` (`.197`)

---

## 6. Orchestration & Application Repositories (`apps/`)

| Submodule | Primary Interface | Role | Docs |
| :--- | :--- | :--- | :--- |
| `apps/datacenter_api` | `play` CLI (Typer + Ansible + Proxmox API) | Cluster-wide Proxmox/VM lifecycle, Ansible orchestration, unified onboarding, repo tool sync & SMTP alerts | [README](../apps/datacenter_api/README.md) · [PROPOSTA_PLAY](../apps/datacenter_api/PROPOSTA_PLAY.md) |
| `apps/membership` | FastAPI + PostgreSQL 16 + Plotly Dash + `lps-member` CLI | GLANCE-inspired SSOT for Members, Titles, Multi-Source Projects, Scholarships/Billing, HPC/VPN, **Admin DNS/IPAM**, Publications & Communications | [README](../apps/membership/README.md) · [Context Index](../apps/membership/context/README.md) |

---

## 7. Authoritative Source Files

- **BIND9 Forward & Reverse Zones:** `services/domain/files/bind/zones/` (`db.lps.ufrj.br`, `db.147.164.146`, `db.1.1.10`)
- **Ansible & Proxmox Inventory:** `apps/datacenter_api/data/hosts`, `apps/datacenter_api/data/cluster.json`
- **SLURM Configuration:** `services/slurmcontrol/files/slurm/slurm.conf`
