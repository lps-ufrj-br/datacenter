# Cluster Operations & Bootstrap Runbook (`RUNBOOK.md`)

Operational guide for provisioning the **LPS / Caloba Cluster** from scratch in the correct dependency order, plus Day-2 administration shortcuts and links to detailed how-to documents.

---

## 1. Recommended Bootstrap Order (From Scratch)

Each service depends on the ones above it — follow this exact sequence when rebuilding the cluster:

| Order | Service / Layer | Submodule | Primary Install Command (on target host) |
| :---: | :--- | :--- | :--- |
| **1** | **DNS Server (`ns.lps.ufrj.br`)** | [`services/domain`](../services/domain/README.md) | `sudo make install` |
| **2** | **Identity (`auth-server`: OpenLDAP + Kerberos)** | [`services/authenticator`](../services/authenticator/README.md) | `sudo make install` |
| **3** | **SLURM Controller (`slurm-server`)** | [`services/slurmcontrol`](../services/slurmcontrol/README.md) | `sudo make install` |
| **4** | **OpenVPN & REST API (`vpn-server`)** | [`services/openvpn`](../services/openvpn/README.md) | `sudo make install` |
| **5** | **Bastion / Login Gateway (`login-server`)** | [`services/bastion`](../services/bastion/README.md) | `sudo make install` |
| **6** | **Physical Hypervisors (`caloba-v01..v16`)** | [`nodes/hostnode`](../nodes/hostnode/README.md) | `apt-get install -y make git && make install` |
| **7** | **Compute Nodes (`caloba10+`)** | [`nodes/worknode`](../nodes/worknode/README.md) | See [worknode README](../nodes/worknode/README.md) |
| **8** | **GitHub Actions Runner (`runner-server`)** | [`services/gitrunner`](../services/gitrunner/README.md) | `sudo make install` |
| **9** | **Orchestration & Portal** | [`apps/datacenter_api`](../apps/datacenter_api/README.md) · [`apps/membership`](../apps/membership/README.md) | `pip install -e apps/datacenter_api` |

---

## 2. Day-2 Administration Cheat Sheet

### Identity & Access (`auth-server` / `vpn-server` / `datacenter_api`)
```bash
# On auth-server (OpenLDAP + Kerberos)
sudo auth-user list
sudo auth-user create maria.silva --group lps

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
sudo runner-ctl add lorenzetti --url https://github.com/lorenzetti-hep/lorenzetti --token "$GH_TOKEN"
sudo runner-ctl logs lorenzetti -n 100 -f
sudo runner-ctl prune-docker --hours 168
```

---

## 3. Detailed Operational How-To Guides (from `apps/datacenter_api/docs/`)

- [Infrastructure Overview](../apps/datacenter_api/docs/Infrastructure.md)
- [How to Install Debian](../apps/datacenter_api/docs/How_to_Install_Debian.md)
- [How to Install Proxmox](../apps/datacenter_api/docs/How_to_install_Proxmox.md)
- [How to Create a Bootable Pendrive](../apps/datacenter_api/docs/How_to_create_bootable_pendrive.md)
- [How to Fix MSI Network Board](../apps/datacenter_api/docs/How_to_fix_network_board_MSI.md)
- [How to Create an Account](../apps/datacenter_api/docs/How_to_create_account.md)
- [How to Use SLURM](../apps/datacenter_api/docs/How_to_use_slurm.md) & [How to Use `sbatch`](../apps/datacenter_api/docs/How_to_use_sbatch.md)
- [How to Build a Singularity Image](../apps/datacenter_api/docs/How_to_build_a_singularity_image.md) & [How to Use Singularity](../apps/datacenter_api/docs/How_to_use_singularity.md)
