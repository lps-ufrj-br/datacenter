# LPS Datacenter Sandbox (Mini-Caloba HPC Cluster in Docker)

Isolated, reproducible local testbed emulating the **LPS / Caloba Cluster** using **Docker Compose** on a dedicated `172.28.147.0/24` subnet — **zero modifications** to `services/*` or `nodes/*` and **zero routing conflicts** with the real `146.164.147.0/24` UFRJ/VPN network.

---

## 1. Container Topology, IPs, Ports & Credentials

| Container | Hostname | Internal IP | Host Endpoint | Default Key / Notes |
| :--- | :--- | :--- | :--- | :--- |
| **`sandbox-nfs`** | `storage01` | `172.28.147.202` | *(internal `:2049`)* | NFS-Ganesha (NFSv4 userspace): `/volume1/market_place`, `/volume1/homes`, `/shares/projects` |
| **`sandbox-ns`** | `ns` | `172.28.147.2` | [`http://localhost:8082/docs`](http://localhost:8082/docs) | BIND9 + `lps-domain-api` · Key: `sandbox-domain-key-2026` |
| **`sandbox-auth`** | `auth-server` | `172.28.147.3` | [`http://localhost:8081/docs`](http://localhost:8081/docs) | OpenLDAP + MIT Kerberos (`LPS.UFRJ.BR`) + `lps-auth-api` · Key: `sandbox-auth-key-2026` · Default users: **`cluster`**, **`joao.pinto`** (`sandbox1234`) |
| **`sandbox-slurm`** | `slurm-server` | `172.28.147.4` | *(internal `:6817`)* | Munge master + `slurmctld` + `nslcd` + `slurm-ctl` |
| **`sandbox-vpn`** | `vpn-server` | `172.28.147.6` | [`http://localhost:8080/docs`](http://localhost:8080/docs) | EasyRSA PKI + `openvpn-api` · Key: `sandbox-vpn-key-2026` |
| **`sandbox-node`** | `caloba10` | `172.28.147.10` | *(internal `:6818`, `:22`)* | Compute node (`slurmd` + Munge + `nslcd` + `sshd` + `worknode` repo) |
| **`sandbox-hostnode`** | `caloba-v01` | `172.28.147.101` | *(internal `:22`)* | Simulated Proxmox VE hypervisor (`sshd` as `root`/`sandbox1234` + `hostnode` repo) |
| **`sandbox-bastion`** | `login-server` | `172.28.147.41` | **`ssh -p 2222 cluster@localhost`** | SSH gateway (PAM Kerberos + `nslcd` + `pam_mkhomedir` + `slurm-client`) · Password: **`sandbox1234`** |
| **`sandbox-mailpit`** | `mailpit` | `172.28.147.25` | [`http://localhost:8025`](http://localhost:8025) (`:1025` SMTP) | Local fake SMTP server + Web Inbox (`cluster@lps.ufrj.br`) |
| **`sandbox-client`** | `client` | `172.28.147.50` | `make shell` | **`play` (`datacenter_api`)**, all 3 SDKs (`lps-domain-api`, `lps-auth-api`, `lps-openvpn-api`), CLIs, `dig`, `ldapsearch`, `kinit`, `pytest` |

### Default Pre-Seeded User Accounts (LDAP + Kerberos + `/home`)

On first startup, `sandbox-auth` automatically provisions **only** two default sandbox users in **OpenLDAP**, **MIT Kerberos (`LPS.UFRJ.BR`)**, and the shared **`/home`** NFS volume (both with password **`sandbox1234`**, configurable via `SANDBOX_DEFAULT_PASSWORD` in `.env`):

| Username (`uid`) | Full Name (`cn`) | `uidNumber` | Groups | Home Directory | Password |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`cluster`** | `Cluster Admin` | `10000` | `lps` | `/home/cluster` | `sandbox1234` |
| **`joao.pinto`** | `Joao Pinto` | `10001` | `lps`, `atlas` | `/home/joao.pinto` | `sandbox1234` |

- Initial `/home` contents contain **only** `/home/cluster` and `/home/joao.pinto`.
- Any additional user you create manually via `auth-user create` receives `uidNumber >= 10002` and has its `/home/<user>` created automatically on first SSH login.
- Immediate SSH login: `ssh -p 2222 cluster@localhost` or `ssh -p 2222 joao.pinto@localhost` (password: `sandbox1234`).

---

## 2. Step-by-Step Quick Start

All commands can be run from inside `datacenter/sandbox/` (`make <target>`) or from the `datacenter/` root (`make sandbox-<target>`).

### Step 1 (Optional — Production-Parity SLURM Build)
Compile SLURM **`24.11.1`** into the shared NFS volume (`/mnt/market_place/slurm_build/slurm-24.11.1_1.0_<arch>.deb`). Because it is cached in `sandbox_market_place`, you only compile once:

```bash
cd sandbox
make build-slurm
```

*(Want to start in ~30 seconds without compiling SLURM? Skip Step 1 and run `make up-fast`, which uses Debian 13 APT SLURM packages.)*

### Step 2 — Start All 9 Services
```bash
make up         # Uses compiled slurm-*.deb if built (falls back to APT otherwise)
# or:
make up-fast    # Explicitly uses Debian APT SLURM packages
```

Check container status, REST `/health` endpoints, and SLURM compute node registration:
```bash
make status
```

### Step 3 — Run the Full End-to-End Test Suite
```bash
make test
```

`make test` executes `sandbox/tests/test_e2e_sandbox.py` inside `sandbox-client` and verifies:
1. Shared storage writes (`/mnt/market_place` & `/mnt/shared/storage03/projects`).
2. **Domain API (`:8082`) + BIND9:** Stage → Diff → `named-checkzone` → Commit (`rndc reload`) → live `dig` (`A` & `PTR`) → Rollback.
3. **Pre-seeded Accounts (`cluster` & `joao.pinto`):** LDAP + Kerberos sync (`inconsistent_count == 0`), `/home` contains only `cluster` & `joao.pinto`, immediate SSH login as `cluster`.
4. **Full Researcher Lifecycle (`joao.pinto`):** atomic delete + re-create in OpenLDAP/Kerberos → live `ldapsearch` → OpenVPN `.ovpn` issuance & rotation → **real SSH into `sandbox-bastion`** → `id` (`atlas` group) → `sinfo` → `srun -N1 hostname` returns **`caloba10`** → writes/cleans up test file in `/home/joao.pinto` → Kerberos `lock` rejects SSH → Auth + VPN backups → restores `joao.pinto` unlocked with password `sandbox1234`.
5. **Production Rollout (`play tools update`):** runs `play tools update --all` via real Ansible + SSH against `slurm-server`, `caloba10` (proving atomic NFS symlink → local `/etc/slurm/slurm.conf` conversion + resilient systemd units), and `caloba-v01` (non-disruptive `hostnode` sysctl + CLI update).

To also run the live **power outage simulation** (stops `sandbox-nfs` + `sandbox-slurm`, reboots `caloba10` offline, then brings NFS + controller back and verifies `caloba10` auto-recovers to `idle` without `play slurm restart`):
```bash
make test-power-outage
```

---

## 3. Manual Walkthroughs

### A. Interactive Admin Shell (`make shell`)
```bash
make shell

# Domain DNS (Stage -> Diff -> Commit -> dig)
domain-dns health
domain-dns ipam 146.164.147.0/24
domain-dns add test-vm 146.164.147.220 --stage
domain-dns changes
domain-dns commit -m "Test host from sandbox"
dig @172.28.147.2 test-vm.lps.ufrj.br

# Identity (OpenLDAP + Kerberos) — cluster & joao.pinto are pre-seeded
auth-user health
auth-user list
auth-user create ana.souza --first-name Ana --last-name Souza --mail ana.souza@lps.ufrj.br --extra-group atlas --no-need-change

# OpenVPN (.ovpn)
vpn-user health
vpn-user create joao.pinto -d /tmp/ovpn
```

### B. Real SSH Login & SLURM Job from Your Host Terminal
Log in immediately using either pre-seeded account (**`cluster`** or **`joao.pinto`**, password **`sandbox1234`**), or any user created with `auth-user create`:

```bash
ssh -p 2222 cluster@localhost      # password: sandbox1234
# or:
ssh -p 2222 joao.pinto@localhost   # password: sandbox1234
# Inside login-server:
id
sinfo
srun -N1 hostname      # -> caloba10
```

### C. Connecting `apps/membership` to the Sandbox
In **Admin → Integrations**, point the providers to:
- **`domain_api`:** `http://localhost:8082` · Key: `sandbox-domain-key-2026`
- **`kerberos_api` (`auth_api`):** `http://localhost:8081` · Key: `sandbox-auth-key-2026`
- **`openvpn_api`:** `http://localhost:8080` · Key: `sandbox-vpn-key-2026`
- **`smtp_google` (dev override):** `localhost:1025` (view captured emails at [`http://localhost:8025`](http://localhost:8025))

---

## 4. Customization & Troubleshooting

- **Use production BIND9 zones instead of test zones:**
  ```bash
  SANDBOX_ZONES_DIR=../services/domain/files/bind/zones make reset
  ```
- **Force direct Docker volumes if your runtime blocks NFSv4 mount:**
  ```bash
  SANDBOX_NFS_MODE=volume make up
  ```
- **Wipe all state (LDAP, Kerberos, PKI, DNS zones) and start fresh:**
  ```bash
  make reset
  ```
- **Follow logs of a specific service:**
  ```bash
  docker compose logs -f sandbox-slurm sandbox-node
  ```
