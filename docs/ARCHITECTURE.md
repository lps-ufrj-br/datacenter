# Cluster Architecture (`ARCHITECTURE.md`)

This document describes the high-level architecture of the **LPS / UFRJ Datacenter & Caloba HPC Cluster**, connecting all 11 component repositories managed under `datacenter/`.

---

## 1. Network & Service Topology

The infrastructure operates across two primary networks:
- **Public / Institutional LAN (`146.164.147.0/24`, Gateway `146.164.147.1`):** Core infrastructure services, Proxmox service hypervisors (`service01–03`), bastion login gateway, OpenVPN gateway, and GitHub Actions runner server.
- **Internal HPC & Storage Network (`10.1.1.0/24`):** Physical GPU/CPU hypervisors (`caloba-v01..v16`), SLURM compute VMs (`caloba10+`), and shared NAS/NFS storage appliances (`10.1.1.202`, `10.1.1.204`).

```mermaid
flowchart TB
    Internet(("External Users / GitHub"))

    subgraph DMZ["Institutional LAN — 146.164.147.0/24 (GW: 146.164.147.1)"]
        DNS["services/domain\nns.lps.ufrj.br\n146.164.147.2 (BIND9)"]
        AUTH["services/authenticator\nauth-server\n146.164.147.3 (LDAP + Kerberos)"]
        SLURM["services/slurmcontrol\nslurm-server\n146.164.147.4 (slurmctld)"]
        VPN["services/openvpn\nvpn-server\n146.164.147.6 (3000/udp + REST API)"]
        BASTION["services/bastion\nlogin-server\n146.164.147.41 (SSH + 2FA)"]
        RUNNER["services/gitrunner\nrunner-server\n146.164.147.44 (GH Actions + Docker)"]
        PROX_SVC["Proxmox Service Hosts\nservice01..03 (146.164.147.101–103)"]
    end

    subgraph Control["Orchestration & Web Platforms (apps/)"]
        PLAY["apps/datacenter_api\n(`play` CLI + Ansible + SMTP)"]
        MEMB["apps/membership\n(FastAPI + Postgres + Dash Portal)"]
    end

    subgraph Cluster["Internal Compute & Storage — 10.1.1.0/24"]
        HOSTS["nodes/hostnode\ncaloba-v01..v16 (10.1.1.101–116)\nKVM / VFIO GPU Passthrough"]
        WORKERS["nodes/worknode\ncaloba10+ (10.1.1.10+)\nslurmd + pam_slurm_adopt"]
        NFS["Shared Storage (NFS)\n10.1.1.202 (/mnt/market_place)\n10.1.1.204 (/mnt/shared/storage03)"]
    end

    Internet -->|"UDP 3000 (OpenVPN)"| VPN
    Internet -->|"SSH + Opt-in 2FA"| BASTION
    RUNNER -->|"HTTPS Outbound Polling"| Internet

    BASTION --> SLURM
    BASTION --> WORKERS
    SLURM --> WORKERS
    HOSTS --> WORKERS

    AUTH -. "Identity (LDAP + KRB5)" .-> BASTION
    AUTH -. "Identity (LDAP + KRB5)" .-> SLURM
    AUTH -. "Identity (LDAP + KRB5)" .-> WORKERS

    NFS -. "NFSv3/v4 Mounts" .-> VPN
    NFS -. "NFSv3/v4 Mounts" .-> RUNNER
    NFS -. "NFSv3/v4 Mounts" .-> WORKERS

    PLAY --> AUTH
    PLAY --> VPN
    PLAY --> SLURM
    PLAY --> WORKERS
    MEMB --> AUTH
    MEMB --> VPN
```

---

## 2. Core Architectural Principles Across All Repositories

1. **Standardized Base OS:** Core infrastructure servers (`domain`, `authenticator`, `slurmcontrol`, `openvpn`, `bastion`, `gitrunner`) target **Debian GNU/Linux 13 (Trixie)** with numbered idempotent provisioning scripts (`scripts/01_*.sh`..`06_*.sh`), centralized `config.env`, `Makefile`, and Docker validation (`tests/test_in_docker.sh`).
2. **Persistent Static DNS:** All servers disable conflicting resolvers (`systemd-resolved`, `NetworkManager`, `dhcpcd` resolv hook) and lock `/etc/resolv.conf` (`chattr +i`) pointing first to `146.164.147.2` (`ns.lps.ufrj.br`).
3. **Resilient Storage Mounts:** Shared NFS mounts (`/mnt/market_place`, `/mnt/shared/storage03/projects`) use `_netdev,nofail,nolock,timeo=14,retrans=2,intr` plus `DefaultTimeoutStopSec=10s` so NAS outages never hang node boot or shutdown.
4. **Canonical Usernames (`first.lastname`):** OpenLDAP `uid`, MIT Kerberos principals (`<user>@LPS.UFRJ.BR`), OpenVPN client Common Names, and `membership` records share the strict lowercase `first.lastname` convention.
5. **Typed Python Tooling:** Administrative CLIs (`auth-user`, `slurm-ctl`, `vpn-user`, `vpn-backup`, `runner-ctl`, `play`, `lps-member`) standardize on **Python 3 + Typer + Rich + `typing`** (using Debian 13 APT packages on hosts where no venv is needed, and FastAPI + Pydantic v2 in containerized REST services).

---

## 3. Shared Storage Layout (NFS)

| NFS Share | Mount Point | Consumers | Purpose |
| :--- | :--- | :--- | :--- |
| `10.1.1.202:/volume1/market_place` | `/mnt/market_place` | `vpn-server`, `runner-server`, cluster nodes | OpenVPN persistent PKI volume & backups, shared containers/datasets |
| `10.1.1.204:/shares/projects` | `/mnt/shared/storage03/projects` | `runner-server`, `worknode` | Shared research project datasets and artifacts |

---

## 4. Deep-Dive Module Links

- **DNS Architecture:** [`services/domain/README.md`](../services/domain/README.md)
- **OpenLDAP & MIT Kerberos:** [`services/authenticator/README.md`](../services/authenticator/README.md)
- **SLURM & `pam_slurm_adopt`:** [`services/slurmcontrol/README.md`](../services/slurmcontrol/README.md)
- **OpenVPN & REST Sidecar:** [`services/openvpn/README.md`](../services/openvpn/README.md)
- **Membership Platform (Hexagonal + DDD + Dash):** [`apps/membership/context/ARCHITECTURE.md`](../apps/membership/context/ARCHITECTURE.md)
