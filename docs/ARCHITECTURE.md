# Cluster Architecture (`ARCHITECTURE.md`)

This document describes the high-level architecture of the **LPS / UFRJ Datacenter & Caloba HPC Cluster**, connecting all 11 component repositories managed under `datacenter/`.

---

## 1. Network & Service Topology

The infrastructure operates across two primary networks:
- **Public / Institutional LAN (`146.164.147.0/24`, Gateway `146.164.147.1`):** Core infrastructure services (with headless FastAPI control planes restricted to this LAN via UFW), Proxmox service hypervisors (`service01–03`), bastion login gateway, OpenVPN gateway, and GitHub Actions runner server.
- **Internal HPC & Storage Network (`10.1.1.0/24`):** Physical GPU/CPU hypervisors (`caloba-v01..v20`), SLURM compute VMs (`caloba10+`), and shared NAS/NFS storage appliances (`10.1.1.202–205`).

```mermaid
flowchart TB
    Internet(("External Users / GitHub"))

    subgraph DMZ["Institutional LAN — 146.164.147.0/24 (GW: 146.164.147.1)"]
        DNS["services/domain\nns.lps.ufrj.br (146.164.147.2)\nBIND9 :53 + lps-domain-api :8082"]
        AUTH["services/authenticator\nauth-server (146.164.147.3)\nLDAP + KRB5 + lps-auth-api :8081"]
        SLURM["services/slurmcontrol\nslurm-server (146.164.147.4)\nslurmctld :6817"]
        VPN["services/openvpn\nvpn-server (146.164.147.6)\nOpenVPN :3000/udp + REST API :8080"]
        BASTION["services/bastion\nlogin.lps.ufrj.br (146.164.147.41)\nSSH + Opt-in 2FA"]
        RUNNER["services/gitrunner\nrunner-server (146.164.147.44)\nGH Actions + Docker"]
        PROX_SVC["Proxmox Service Hosts\nservice01..03 (146.164.147.101–103)"]
    end

    subgraph Control["Orchestration & Web Platforms (apps/)"]
        PLAY["apps/datacenter_api\n(`play` CLI + Proxmox API + Ansible)"]
        MEMB["apps/membership\n(FastAPI + Postgres + Dash Portal)"]
    end

    subgraph Cluster["Internal Compute & Storage — 10.1.1.0/24"]
        HOSTS["nodes/hostnode\ncaloba-v01..v20 (10.1.1.101–120)\nKVM / VFIO GPU Passthrough"]
        WORKERS["nodes/worknode\ncaloba10+ (10.1.1.10+)\nslurmd + pam_slurm_adopt"]
        NFS["Shared Storage (NFS)\nstorage01 (10.1.1.202)\nstorage02..04 (10.1.1.203–205)"]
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
    PLAY --> HOSTS
    PLAY --> WORKERS
    MEMB -->|"lps-auth-api :8081"| AUTH
    MEMB -->|"lps-openvpn-api :8080"| VPN
    MEMB -->|"lps-domain-api :8082"| DNS
```

---

## 2. Core Architectural Principles Across All Repositories

1. **Standardized Base OS:** Core infrastructure servers (`domain`, `authenticator`, `slurmcontrol`, `openvpn`, `bastion`, `gitrunner`) target **Debian GNU/Linux 13 (Trixie)** with numbered idempotent provisioning scripts (`scripts/00_*.sh`..`07_*.sh`), `config.env`, `Makefile` (including safe in-place `sudo make update` on running production servers), and Docker validation (`tests/test_in_docker.sh`).
2. **Headless Control Plane Pattern (`server/` + `api/`):** Core services (`openvpn`, `authenticator`, `domain`) expose a headless FastAPI REST server (`X-API-Key` fail-closed + UFW LAN-scoped `146.164.147.0/24`) paired with an installable Python SDK & Typer/Rich CLI (`lps-openvpn-api`, `lps-auth-api`, `lps-domain-api`). Consumer apps (`apps/membership`, `apps/datacenter_api`) install these SDKs directly from Git tags (`#subdirectory=api`) — never copying client code across repositories.
3. **Persistent Static DNS:** All servers disable conflicting resolvers (`systemd-resolved`, `NetworkManager`, `dhcpcd` resolv hook) and lock `/etc/resolv.conf` (`chattr +i`) pointing first to `146.164.147.2` (`ns.lps.ufrj.br`).
4. **Resilient Storage Mounts:** Shared NFS mounts (`/mnt/market_place`, `/mnt/shared/storage03/projects`) use `_netdev,nofail,nolock,timeo=14,retrans=2,intr` plus `DefaultTimeoutStopSec=10s` so NAS outages never hang node boot or shutdown.
5. **Canonical Usernames (`first.lastname`):** OpenLDAP `uid`, MIT Kerberos principals (`<user>@LPS.UFRJ.BR`), OpenVPN client Common Names, and `membership` records share the strict lowercase `first.lastname` convention.

---

## 3. Shared Storage Layout (NFS)

| NFS Share | Mount Point | Consumers | Purpose |
| :--- | :--- | :--- | :--- |
| `10.1.1.202:/volume1/market_place` | `/mnt/market_place` | `vpn-server`, `runner-server`, cluster nodes | OpenVPN persistent PKI volume & backups, LDAP/KRB dumps, SLURM build, NVIDIA drivers |
| `10.1.1.202:/volume1/homes` | `/home` | `login`, `worknode` | Centralized user home directories |
| `10.1.1.204:/shares/projects` | `/mnt/shared/storage03/projects` | `runner-server`, `worknode` | Shared research project datasets and artifacts |

---

## 4. Deep-Dive Module Links

- **DNS & Transactional BIND9 API (`:8082`):** [`services/domain/README.md`](../services/domain/README.md) · [`SPEC_APP.md`](../services/domain/SPEC_APP.md)
- **OpenLDAP, MIT Kerberos & Auth API (`:8081`):** [`services/authenticator/README.md`](../services/authenticator/README.md) · [`server/README.md`](../services/authenticator/server/README.md) · [`api/README.md`](../services/authenticator/api/README.md)
- **SLURM & `pam_slurm_adopt`:** [`services/slurmcontrol/README.md`](../services/slurmcontrol/README.md)
- **OpenVPN & REST Sidecar (`:8080`):** [`services/openvpn/README.md`](../services/openvpn/README.md)
- **Membership Platform (Hexagonal + DDD + Dash):** [`apps/membership/context/ARCHITECTURE.md`](../apps/membership/context/ARCHITECTURE.md)
