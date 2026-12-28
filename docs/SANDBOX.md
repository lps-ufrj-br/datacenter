# Proposta Técnica — LPS Datacenter Sandbox (`datacenter/sandbox/`)

Especificação arquitetural e plano de implementação da **LPS Datacenter Sandbox**: uma bancada local completa em **Docker Compose** que emula o **Cluster Caloba** de ponta a ponta (NFSv4, DNS BIND9, OpenLDAP + MIT Kerberos, OpenVPN PKI, SLURM compilado em `slurm_build`, Compute Node `caloba10`, Bastion SSH e Mailpit), mantendo **zero alterações** nos repositórios `services/*` e `nodes/*`.

> **Status:** Implementado (`v1.0.0`) — ver [`sandbox/README.md`](../sandbox/README.md) e [`sandbox/Makefile`](../sandbox/Makefile).
> **Pasta alvo:** `datacenter/sandbox/` (com `sandbox/Makefile` e `sandbox/README.md` dedicados).
> **SO Base dos Containers:** Debian GNU/Linux 13 (Trixie), espelhando os servidores reais do LPS.
> **Compatibilidade:** macOS (Apple Silicon `arm64` / Intel `amd64` via Docker Desktop) e Linux (`amd64` / `arm64`).

---

## 1. Princípios de Design

1. **Zero alterações nos submódulos (`services/*`, `nodes/*`):**
   - Os repositórios `services/domain`, `services/authenticator`, `services/openvpn`, `services/slurmcontrol`, `services/bastion` e `nodes/worknode` **não são modificados**.
   - Toda customização da bancada (chaves, zonas de teste, `slurm.conf` de sandbox, `ganesha.conf`, Dockerfiles, entrypoints e `Makefile`) fica isolada em `datacenter/sandbox/`.
2. **Sem conflito com a VPN ou rede real do LPS/UFRJ:**
   - A bridge Docker usa **`172.28.147.0/24`**, espelhando os **últimos octetos reais** do cluster (`.2` = DNS, `.3` = Auth, `.4` = SLURM, `.6` = VPN, `.10` = `caloba10`, `.41` = Bastion, `.202` = NFS).
   - O BIND9 interno em `sandbox-ns` serve normalmente as zonas `146.164.147.0/24` e `10.1.1.0/24` (zonas de teste em `sandbox/zones/db.*`), evitando qualquer conflito de rota no seu Mac/Linux enquanto a VPN real estiver conectada.
3. **Storage NFSv4 Real em Userspace (`NFS-Ganesha`) + Fallback Seguro:**
   - `sandbox-nfs` (`172.28.147.202`) roda **NFS-Ganesha** (100% userspace, sem depender do módulo de kernel `nfsd` do host), exportando `/volume1/market_place`, `/volume1/homes` e `/shares/projects`.
   - Containers clientes tentam `mount -t nfs4` via `cap_add: [SYS_ADMIN]` (sem `--privileged` full) e caem automaticamente para volume Docker compartilhado no mesmo path caso o ambiente bloqueie `mount` (ex.: CI restrito).
4. **Compilação Real do SLURM em `/mnt/market_place/slurm_build`:**
   - Um container dedicado (`sandbox-slurm-builder`, acionado via `make build-slurm`) executa o pipeline de compilação do SLURM **`24.11.1`** (idêntico ao `services/slurmcontrol/scripts/build_slurm_deb.sh`, com detecção automática de arquitetura `amd64`/`arm64`) e gera `slurm-24.11.1_1.0_<arch>.deb` em `/mnt/market_place/slurm_build` (cacheado em volume persistente!).
   - `sandbox-slurm`, `sandbox-node` e `sandbox-bastion` consomem exatamente esse `.deb` + `munge.key` + `slurm.conf` diretamente de `/mnt/market_place/slurm_build/` — **reproduzindo fielmente o fluxo de produção do LPS**.
   - Para smoke tests ultrarrápidos (~30s), também suportamos `SLURM_INSTALL_MODE=apt` (fallback automático para pacotes Debian APT caso o `.deb` ainda não tenha sido compilado).

---

## 2. Arquitetura e Mapa Completo de IPs, Hostnames e Portas

```mermaid
flowchart TB
    Dev(["👤 Desenvolvedor / Browser / apps/membership"])

    subgraph Net["Rede Docker Isolada: lps-sandbox (172.28.147.0/24)"]
        NFS["sandbox-nfs (storage01)\n172.28.147.202 :2049\nNFSv4 Ganesha\n/volume1/market_place\n/volume1/homes\n/shares/projects"]
        BUILDER["sandbox-slurm-builder\n(profile: builder)\nCompila SLURM 24.11.1 .deb\n-> /mnt/market_place/slurm_build"]

        NS["sandbox-ns (ns)\n172.28.147.2\nBIND9 :53 + lps-domain-api :8082"]
        AUTH["sandbox-auth (auth-server)\n172.28.147.3\nslapd :389 + krb5kdc :88\n+ lps-auth-api :8081"]
        SLURM["sandbox-slurm (slurm-server)\n172.28.147.4\nMunge master + slurmctld :6817\n+ nslcd + slurm-ctl"]
        VPN["sandbox-vpn (vpn-server)\n172.28.147.6\nEasyRSA PKI + openvpn-api :8080"]
        NODE["sandbox-node (caloba10)\n172.28.147.10\nMunge + slurmd :6818\n+ nslcd + krb5 + sshd"]
        BASTION["sandbox-bastion (login-server)\n172.28.147.41\nsshd :22 (PAM KRB5 + nslcd + mkhomedir)\n+ slurm-client + set2fa"]
        MAIL["sandbox-mailpit (mailpit)\n172.28.147.25\nSMTP :1025 + Web UI :8025"]
        CLIENT["sandbox-client (client)\n172.28.147.50\n3 SDKs + 3 CLIs + dig + ldap + kinit + pytest"]
    end

    Dev -->|"http://localhost:8082/docs"| NS
    Dev -->|"http://localhost:8081/docs"| AUTH
    Dev -->|"http://localhost:8080/docs"| VPN
    Dev -->|"http://localhost:8025"| MAIL
    Dev -->|"ssh -p 2222 user@localhost"| BASTION

    BUILDER -. "publica slurm-*.deb" .-> NFS
    SLURM -. "publica munge.key + slurm.conf" .-> NFS
    NFS -. "NFSv4 /mnt/market_place & /home" .-> AUTH
    NFS -. "NFSv4 /mnt/market_place" .-> VPN
    NFS -. "NFSv4 /mnt/market_place & /home" .-> NODE
    NFS -. "NFSv4 /mnt/market_place & /home" .-> BASTION
    NFS -. "NFSv4 /mnt/market_place" .-> CLIENT

    BASTION -->|"NSS LDAP + PAM KRB5"| AUTH
    SLURM -->|"NSS LDAP"| AUTH
    NODE -->|"NSS LDAP + KRB5"| AUTH
    BASTION -->|"sinfo / srun / sbatch"| SLURM
    SLURM -->|"dispatch job :6818"| NODE
    CLIENT -->|"REST APIs + dig + ldap + kinit + ssh"| NS
    CLIENT --> AUTH
    CLIENT --> VPN
    CLIENT --> BASTION
```

### Tabela de Endereçamento, Portas e Credenciais da Sandbox

| Container | Hostname (interno) | IP na `172.28.147.0/24` | Espelho Produção | Porta Exposta no Host | Credencial / Chave Padrão (`sandbox/.env`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`sandbox-nfs`** | `storage01` | `172.28.147.202` | `10.1.1.202` | *(apenas interno `:2049`)* | Exports NFSv4 sem root-squash (somente rede sandbox) |
| **`sandbox-ns`** | `ns` | `172.28.147.2` | `146.164.147.2` | `localhost:8082` (`/docs`) | `DOMAIN_API_KEY=sandbox-domain-key-2026` |
| **`sandbox-auth`** | `auth-server` | `172.28.147.3` | `146.164.147.3` | `localhost:8081` (`/docs`) | `AUTH_API_KEY=sandbox-auth-key-2026` · Usuários padrão: **`cluster`** e **`joao.pinto`** (`sandbox1234`, LDAP + Kerberos + `/home`) · Admin LDAP/KDC: `sandboxadmin` |
| **`sandbox-slurm`** | `slurm-server` | `172.28.147.4` | `146.164.147.4` | *(interno `:6817`)* | `munge.key` gerada automaticamente em `/mnt/market_place/slurm_build/` |
| **`sandbox-vpn`** | `vpn-server` | `172.28.147.6` | `146.164.147.6` | `localhost:8080` (`/docs`) | `OPENVPN_API_KEY=sandbox-vpn-key-2026` (CA sem passphrase) |
| **`sandbox-node`** | `caloba10` | `172.28.147.10` | `10.1.1.10` | *(interno `:6818`, `:22`)* | Autenticação Munge + LDAP/Kerberos |
| **`sandbox-mailpit`** | `mailpit` | `172.28.147.25` | Google SMTP | `localhost:8025` (UI) · `1025` | Sem senha (SMTP fake local) |
| **`sandbox-bastion`** | `login-server` | `172.28.147.41` | `146.164.147.41` | **`localhost:2222`** (SSH) | Login imediato com **`cluster`** ou **`joao.pinto`** (`sandbox1234`), ou qualquer conta criada na `lps-auth-api` |
| **`sandbox-client`** | `client` | `172.28.147.50` | Workstation | *(acesso via `make shell`)* | Pré-configurado com todas as URLs e chaves da sandbox |

---

## 3. Estrutura de Diretórios (`datacenter/sandbox/`)

```text
datacenter/
├── Makefile                                  # Adiciona atalhos delegados: sandbox-up, sandbox-build-slurm, sandbox-test, sandbox-down
├── docs/
│   └── SANDBOX.md                            # Esta especificação
└── sandbox/
    ├── Makefile                              # Makefile próprio e completo da sandbox (uso direto em cd sandbox && make ...)
    ├── README.md                             # Manual passo a passo (IPs, portas, build SLURM, testes manuais, troubleshooting)
    ├── .env                                  # Variáveis da sandbox (chaves, SLURM_VERSION, SLURM_INSTALL_MODE, SANDBOX_ZONES_DIR)
    ├── docker-compose.yaml                   # Definição dos 9 serviços + profile `builder` (sandbox-slurm-builder)
    ├── config/
    │   ├── ganesha.conf                      # Exports NFSv4 userspace (/volume1/market_place, /volume1/homes, /shares/projects)
    │   ├── krb5.conf                         # Realm LPS.UFRJ.BR -> kdc = 172.28.147.3
    │   ├── nslcd.conf                        # NSS LDAP -> uri ldap://172.28.147.3 / base dc=lps,dc=ufrj,dc=br
    │   └── slurm.conf                        # slurm.conf específico da sandbox (ClusterName=caloba-sandbox, NodeName=caloba10)
    ├── zones/                                # Zonas DNS dedicadas da sandbox (determinísticas)
    │   ├── db.lps.ufrj.br
    │   ├── db.147.164.146
    │   └── db.1.1.10
    ├── images/
    │   ├── common/
    │   │   ├── mount_nfs.sh                  # Helper: tenta mount -t nfs4; fallback limpo p/ volume compartilhado
    │   │   └── install_slurm_from_build.sh   # Helper: instala slurm-*.deb de /mnt/market_place/slurm_build (ou fallback APT)
    │   ├── nfs/
    │   │   ├── Dockerfile                    # Debian 13 + nfs-ganesha + nfs-ganesha-vfs
    │   │   └── entrypoint.sh
    │   ├── slurm-builder/
    │   │   ├── Dockerfile                    # Debian 13 + build-essential + fpm (para compilar SLURM 24.11.1)
    │   │   └── build.sh                      # Compila SLURM 24.11.1 em /mnt/market_place/slurm_build (amd64/arm64)
    │   ├── domain/
    │   │   ├── Dockerfile                    # Debian 13 + bind9 + lps-domain-api (copiado de ../services/domain)
    │   │   └── entrypoint.sh
    │   ├── authenticator/
    │   │   ├── Dockerfile                    # Debian 13 + slapd + krb5-kdc + lps-auth-api (copiado de ../services/authenticator)
    │   │   └── entrypoint.sh
    │   ├── openvpn/
    │   │   ├── Dockerfile                    # FROM openvpn-api base + nfs-common + entrypoint auto-init PKI
    │   │   └── entrypoint.sh
    │   ├── slurm/
    │   │   ├── Dockerfile                    # Debian 13 + munge + nslcd + slurm-ctl (de ../services/slurmcontrol)
    │   │   └── entrypoint.sh
    │   ├── node/
    │   │   ├── Dockerfile                    # Debian 13 + munge + nslcd + krb5-user + sshd (caloba10)
    │   │   └── entrypoint.sh
    │   ├── bastion/
    │   │   ├── Dockerfile                    # Debian 13 + sshd + libpam-krb5 + nslcd + munge + set2fa (de ../services/bastion)
    │   │   └── entrypoint.sh
    │   └── client/
    │       ├── Dockerfile                    # Debian 13 + 3 SDKs + 3 CLIs + dig + ldap-utils + krb5-user + sshpass + pytest
    │       └── entrypoint.sh
    └── tests/
        └── test_e2e_sandbox.py               # Suíte pytest E2E validando todos os 9 serviços integrados
```

---

## 4. Pipeline de Compilação do SLURM (`slurm_build`) na Sandbox

Na produção do LPS ([`services/slurmcontrol/scripts/build_slurm_deb.sh`](../services/slurmcontrol/scripts/build_slurm_deb.sh)), o SLURM **`24.11.1`** é compilado com `--enable-pam` e empacotado via `fpm` como `.deb` dentro de `/mnt/market_place/slurm_build/`.

Na sandbox reproduzimos esse fluxo com **cache persistente** em volume Docker (`sandbox_market_place`), para que você só compile **uma única vez**:

### 4.1 `sandbox/images/slurm-builder/build.sh`
```bash
#!/usr/bin/env bash
set -euo pipefail

SLURM_BUILD_DIR="${SLURM_BUILD_DIR:-/mnt/market_place/slurm_build}"
SLURM_VERSION="${SLURM_VERSION:-24.11.1}"
PKG_RELEASE="${PKG_RELEASE:-1.0}"
ARCH="$(dpkg --print-architecture)"
JOBS="${BUILD_JOBS:-$(nproc 2>/dev/null || echo 4)}"

PKG_NAME="slurm-${SLURM_VERSION}"
DEB_FILE="${SLURM_BUILD_DIR}/${PKG_NAME}_${PKG_RELEASE}_${ARCH}.deb"

mkdir -p "${SLURM_BUILD_DIR}"

if [[ -f "${DEB_FILE}" && "${FORCE_REBUILD:-false}" != "true" ]]; then
    echo "✅ Cached SLURM package already exists: ${DEB_FILE} (pass FORCE_REBUILD=true to recompile)."
    exit 0
fi

cd "${SLURM_BUILD_DIR}"
TARBALL="slurm-${SLURM_VERSION}.tar.bz2"
if [[ ! -f "${TARBALL}" ]]; then
    echo "📥 Downloading https://download.schedmd.com/slurm/${TARBALL}..."
    wget -q --show-progress "https://download.schedmd.com/slurm/${TARBALL}"
fi

SRC_DIR="slurm-${SLURM_VERSION}"
if [[ ! -d "${SRC_DIR}" ]]; then
    tar -xjf "${TARBALL}"
fi

cd "${SRC_DIR}"
STAGE_DIR="${SLURM_BUILD_DIR}/build-${ARCH}"
rm -rf "${STAGE_DIR}"
mkdir -p "${STAGE_DIR}"

MULTIARCH="$(dpkg-architecture -qDEB_HOST_MULTIARCH)"
echo "⚙️  Configuring SLURM ${SLURM_VERSION} (${ARCH} / ${MULTIARCH})..."
./configure \
    --prefix=/usr \
    --sysconfdir=/etc/slurm \
    --enable-pam \
    --with-pam_dir="/lib/${MULTIARCH}/security/" \
    --without-shared-libslurm

echo "🔨 Compiling SLURM using ${JOBS} jobs..."
make -j"${JOBS}"
make DESTDIR="${STAGE_DIR}" install
make -C contribs/pam_slurm_adopt DESTDIR="${STAGE_DIR}" install || true

echo "📦 Packaging ${DEB_FILE} via fpm..."
fpm -s dir -t deb \
    -a "${ARCH}" \
    -v "${PKG_RELEASE}" \
    -n "${PKG_NAME}" \
    -C "${STAGE_DIR}" \
    --force \
    -p "${DEB_FILE}" \
    .

echo "🎉 Built ${DEB_FILE} successfully!"
```

> **Detalhe importante corrigido para portabilidade (`amd64` + `arm64`):**
> - Usa `--prefix=/usr` + `make DESTDIR="${STAGE_DIR}" install` (em vez de `--prefix=$STAGE_DIR`), garantindo que caminhos internos de plugins (`/usr/lib/slurm`) e `sysconfdir` (`/etc/slurm`) funcionem corretamente quando o `.deb` for instalado nos containers!
> - Detecta `dpkg --print-architecture` e `DEB_HOST_MULTIARCH` automaticamente, funcionando tanto em servidores `amd64` quanto em Macs Apple Silicon (`arm64`)!

### 4.2 Helper de Instalação Compartilhado (`sandbox/images/common/install_slurm_from_build.sh`)
Executado no boot por `sandbox-slurm`, `sandbox-node` e `sandbox-bastion`:

```bash
#!/usr/bin/env bash
set -euo pipefail

SLURM_BUILD_DIR="${SLURM_BUILD_DIR:-/mnt/market_place/slurm_build}"
SLURM_INSTALL_MODE="${SLURM_INSTALL_MODE:-build}"   # build | apt
ARCH="$(dpkg --print-architecture)"
ROLE="${1:-client}"                                 # master | node | client

if command -v sinfo >/dev/null 2>&1; then
    echo "ℹ️  SLURM binaries already installed ($(sinfo -V))."
    exit 0
fi

DEB_PKG="$(find "${SLURM_BUILD_DIR}" -maxdepth 1 -name "slurm-*_${ARCH}.deb" 2>/dev/null | sort -V | tail -n 1 || true)"

if [[ "${SLURM_INSTALL_MODE}" == "build" && -n "${DEB_PKG}" && -f "${DEB_PKG}" ]]; then
    echo "📦 Installing compiled SLURM package from NFS slurm_build: ${DEB_PKG}"
    dpkg -i --force-overwrite "${DEB_PKG}" || apt-get install -f -y
else
    if [[ "${SLURM_INSTALL_MODE}" == "build" ]]; then
        echo "⚠️  No compiled slurm-*_${ARCH}.deb found in ${SLURM_BUILD_DIR}."
        echo "    Run 'make build-slurm' to compile SLURM 24.11.1, or using Debian APT fallback now..."
    fi
    apt-get update -y
    case "${ROLE}" in
        master) DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends slurmctld slurm-client ;;
        node)   DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends slurmd slurm-client ;;
        client) DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends slurm-client ;;
    esac
fi
```

---

## 5. Arquivos de Configuração da Sandbox (Exemplos Completos)

### 5.1 `sandbox/config/slurm.conf` (Específico para a Sandbox)
Mantém a estrutura fiel ao `services/slurmcontrol/files/slurm/slurm.conf` de produção, ajustando apenas o que é necessário para rodar `slurmctld` + `slurmd` dentro de containers Docker sem cgroupsv2 privilegiados:

```ini
# ==============================================================================
# LPS Datacenter Sandbox - slurm.conf
# ClusterName: caloba-sandbox | Controller: slurm-server | Node: caloba10
# ==============================================================================
ClusterName=caloba-sandbox
SlurmctldHost=slurm-server(172.28.147.4)

AuthType=auth/munge
MpiDefault=none
ReturnToService=2

# Container-friendly process tracking (no privileged host cgroupsv2 required)
ProctrackType=proctrack/linuxproc
TaskPlugin=task/none
SwitchType=switch/none

# Ports & State Directories
SlurmctldPort=6817
SlurmdPort=6818
SlurmctldPidFile=/run/slurmctld.pid
SlurmdPidFile=/run/slurmd.pid
StateSaveLocation=/var/spool/slurm/ctld
SlurmdSpoolDir=/var/spool/slurm/d
SlurmUser=slurm
SlurmdUser=root

# Timers & Scheduling
SlurmctldTimeout=120
SlurmdTimeout=300
InactiveLimit=0
MinJobAge=300
KillWait=30
Waittime=0
SchedulerType=sched/backfill
SelectType=select/cons_tres
SelectTypeParameters=CR_Core

# Logging & Lightweight Accounting (no MariaDB required for basic sandbox tests)
AccountingStorageType=accounting_storage/none
JobCompType=jobcomp/none
JobAcctGatherType=jobacct_gather/none
SlurmctldDebug=info
SlurmctldLogFile=/var/log/slurm/slurmctld.log
SlurmdDebug=info
SlurmdLogFile=/var/log/slurm/slurmd.log

# Sandbox Compute Node(s) & Default Partition
NodeName=caloba10 NodeAddr=172.28.147.10 CPUs=2 RealMemory=1024 State=UNKNOWN
PartitionName=cpu Nodes=caloba10 Default=YES MaxTime=01:00:00 State=UP
```

### 5.2 `sandbox/config/ganesha.conf` (Servidor NFSv4 Userspace)
```hcl
NFS_CORE_PARAM {
    NFS_Port = 2049;
    NFS_Protocols = 4;
    Bind_addr = 0.0.0.0;
}

EXPORT_DEFAULTS {
    Access_Type = RW;
    Squash = No_Root_Squash;
    SecType = sys;
    Transports = TCP;
    Protocols = 4;
}

EXPORT {
    Export_Id = 101;
    Path = /volume1/market_place;
    Pseudo = /volume1/market_place;
    FSAL { Name = VFS; }
}

EXPORT {
    Export_Id = 102;
    Path = /volume1/homes;
    Pseudo = /volume1/homes;
    FSAL { Name = VFS; }
}

EXPORT {
    Export_Id = 103;
    Path = /shares/projects;
    Pseudo = /shares/projects;
    FSAL { Name = VFS; }
}
```

### 5.3 `sandbox/images/common/mount_nfs.sh` (Montagem NFSv4 + Fallback)
```bash
#!/usr/bin/env bash
set -euo pipefail

NFS_HOST="${NFS_HOST:-172.28.147.202}"
NFS_MODE="${SANDBOX_NFS_MODE:-auto}" # auto | nfs4 | volume

mkdir -p /mnt/market_place /home /mnt/shared/storage03/projects

if [[ "${NFS_MODE}" == "volume" ]]; then
    echo "💾 [Storage] Using shared Docker volumes directly (SANDBOX_NFS_MODE=volume)."
    exit 0
fi

# Wait briefly for sandbox-nfs port 2049
for _ in $(seq 1 15); do
    if (echo >/dev/tcp/"${NFS_HOST}"/2049) 2>/dev/null; then
        break
    fi
    sleep 1
done

mount_one() {
    local export_path="$1"
    local target_path="$2"
    if mountpoint -q "${target_path}" 2>/dev/null; then
        return 0
    fi
    mount -t nfs4 -o proto=tcp,port=2049,timeo=20,retrans=2 "${NFS_HOST}:${export_path}" "${target_path}"
}

if mount_one "/volume1/market_place" "/mnt/market_place" \
   && mount_one "/volume1/homes" "/home" \
   && mount_one "/shares/projects" "/mnt/shared/storage03/projects"; then
    echo "✅ [Storage] Mounted live NFSv4 exports from ${NFS_HOST}:2049!"
else
    if [[ "${NFS_MODE}" == "nfs4" ]]; then
        echo "❌ [Storage] Strict NFSv4 mount failed!" >&2
        exit 1
    fi
    echo "⚠️  [Storage] NFSv4 kernel mount unavailable in this Docker runtime — using shared Docker volume fallback."
fi
```

### 5.4 `sandbox/config/krb5.conf` e `sandbox/config/nslcd.conf`
```ini
# sandbox/config/krb5.conf
[libdefaults]
    default_realm = LPS.UFRJ.BR
    dns_lookup_realm = false
    dns_lookup_kdc = false
    rdns = false

[realms]
    LPS.UFRJ.BR = {
        kdc = 172.28.147.3
        admin_server = 172.28.147.3
    }

[domain_realm]
    .lps.ufrj.br = LPS.UFRJ.BR
    lps.ufrj.br = LPS.UFRJ.BR
```

```ini
# sandbox/config/nslcd.conf
uid nslcd
gid nslcd
uri ldap://172.28.147.3/
base dc=lps,dc=ufrj,dc=br
base passwd ou=People,dc=lps,dc=ufrj,dc=br
base group ou=group,dc=lps,dc=ufrj,dc=br
```

### 5.5 Zonas DNS de Teste (`sandbox/zones/db.lps.ufrj.br`, `db.147.164.146`, `db.1.1.10`)
```dns
; sandbox/zones/db.lps.ufrj.br — Clean deterministic test zone
$TTL 7200
@     IN   SOA   ns.lps.ufrj.br. netadmin.lps.ufrj.br. (
           2026122700    ; Serial
           7200          ; Refresh
           3600          ; Retry
           31536000      ; Expire
           10800 )       ; Negative Cache TTL

      IN   NS    ns.lps.ufrj.br.
      IN   MX 10 mailpit.lps.ufrj.br.
      IN   TXT   "v=spf1 mx ~all"

; Core services (146.164.147.0/24)
gw                          IN    A     146.164.147.1   ; gateway
ns                          IN    A     146.164.147.2   ; dns service
auth-server                 IN    A     146.164.147.3   ; openldap + kerberos
slurm-server                IN    A     146.164.147.4   ; slurm controller
vpn-server                  IN    A     146.164.147.6   ; openvpn gateway
proxy-server                IN    A     146.164.147.7   ; nginx reverse proxy
login                       IN    A     146.164.147.41  ; ssh bastion
runner-server               IN    A     146.164.147.44  ; github runner
service01                   IN    A     146.164.147.101 ; proxmox services

www                         IN    CNAME proxy-server.lps.ufrj.br.

; Internal HPC & Storage (10.1.1.0/24)
caloba10                    IN    A     10.1.1.10       ; sandbox compute node
caloba60                    IN    A     10.1.1.60       ; gpu node example
storage01                   IN    A     10.1.1.202      ; nfs market_place & homes
storage03                   IN    A     10.1.1.204      ; nfs projects
```

*(Com `db.147.164.146` e `db.1.1.10` contendo os PTRs correspondentes 100% consistentes com ponto final `.`, permitindo testar IPAM, diff, commit, `dig -x` e rollback de forma determinística.)*

---

## 6. `sandbox/docker-compose.yaml` (Trecho Estrutural)

```yaml
name: lps-sandbox

networks:
  lps-sandbox:
    driver: bridge
    ipam:
      config:
        - subnet: 172.28.147.0/24
          gateway: 172.28.147.1

volumes:
  sandbox_market_place:
  sandbox_homes:
  sandbox_projects:
  sandbox_bind_zones:
  sandbox_domain_state:
  sandbox_domain_revisions:
  sandbox_ldap_data:
  sandbox_ldap_config:
  sandbox_krb5_data:

services:
  sandbox-nfs:
    build:
      context: .
      dockerfile: images/nfs/Dockerfile
    container_name: sandbox-nfs
    hostname: storage01
    volumes:
      - sandbox_market_place:/volume1/market_place
      - sandbox_homes:/volume1/homes
      - sandbox_projects:/shares/projects
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.202
    healthcheck:
      test: ["CMD-SHELL", "bash -c 'echo >/dev/tcp/127.0.0.1/2049'"]
      interval: 5s
      timeout: 3s
      retries: 15

  sandbox-slurm-builder:
    profiles: ["builder"]
    build:
      context: .
      dockerfile: images/slurm-builder/Dockerfile
    container_name: sandbox-slurm-builder
    environment:
      SLURM_VERSION: ${SLURM_VERSION:-24.11.1}
      SLURM_BUILD_DIR: /mnt/market_place/slurm_build
      FORCE_REBUILD: ${FORCE_REBUILD:-false}
    volumes:
      - sandbox_market_place:/mnt/market_place
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.240

  sandbox-ns:
    build:
      context: ..
      dockerfile: sandbox/images/domain/Dockerfile
    container_name: sandbox-ns
    hostname: ns
    environment:
      DOMAIN_API_KEY: ${DOMAIN_API_KEY:-sandbox-domain-key-2026}
      DOMAIN_API_BIND: 0.0.0.0
      DOMAIN_API_PORT: 8082
      ZONE_DIR: /etc/bind/zones
    ports:
      - "8082:8082"
    volumes:
      - ${SANDBOX_ZONES_DIR:-./zones}:/seed/zones:ro
      - sandbox_bind_zones:/etc/bind/zones
      - sandbox_domain_state:/var/lib/lps-domain
      - sandbox_domain_revisions:/var/backups/lps-domain/revisions
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.2
    healthcheck:
      test: ["CMD", "curl", "-fsS", "http://127.0.0.1:8082/health"]
      interval: 5s
      timeout: 3s
      retries: 20

  sandbox-auth:
    build:
      context: ..
      dockerfile: sandbox/images/authenticator/Dockerfile
    container_name: sandbox-auth
    hostname: auth-server
    cap_add: [SYS_ADMIN]
    depends_on:
      sandbox-nfs: { condition: service_healthy }
    environment:
      AUTH_API_KEY: ${AUTH_API_KEY:-sandbox-auth-key-2026}
      AUTH_API_BIND: 0.0.0.0
      AUTH_API_PORT: 8081
      LDAP_BASE_DN: dc=lps,dc=ufrj,dc=br
      KERBEROS_REALM: LPS.UFRJ.BR
      SANDBOX_ADMIN_PASSWORD: ${SANDBOX_ADMIN_PASSWORD:-sandboxadmin}
      SANDBOX_NFS_MODE: ${SANDBOX_NFS_MODE:-auto}
    ports:
      - "8081:8081"
    volumes:
      - sandbox_market_place:/mnt/market_place
      - sandbox_ldap_data:/var/lib/ldap
      - sandbox_ldap_config:/etc/ldap/slapd.d
      - sandbox_krb5_data:/var/lib/krb5kdc
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.3
    healthcheck:
      test: ["CMD", "curl", "-fsS", "http://127.0.0.1:8081/health"]
      interval: 5s
      timeout: 3s
      retries: 20

  sandbox-slurm:
    build:
      context: ..
      dockerfile: sandbox/images/slurm/Dockerfile
    container_name: sandbox-slurm
    hostname: slurm-server
    cap_add: [SYS_ADMIN]
    depends_on:
      sandbox-nfs: { condition: service_healthy }
      sandbox-auth: { condition: service_healthy }
    environment:
      SLURM_INSTALL_MODE: ${SLURM_INSTALL_MODE:-build}
      SANDBOX_NFS_MODE: ${SANDBOX_NFS_MODE:-auto}
    volumes:
      - sandbox_market_place:/mnt/market_place
      - sandbox_homes:/home
      - ./config/slurm.conf:/seed/slurm.conf:ro
      - ./config/nslcd.conf:/etc/nslcd.conf:ro
      - ./config/krb5.conf:/etc/krb5.conf:ro
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.4
    healthcheck:
      test: ["CMD-SHELL", "sinfo -h >/dev/null 2>&1"]
      interval: 5s
      timeout: 3s
      retries: 25

  sandbox-vpn:
    build:
      context: ..
      dockerfile: sandbox/images/openvpn/Dockerfile
    container_name: sandbox-vpn
    hostname: vpn-server
    cap_add: [SYS_ADMIN]
    depends_on:
      sandbox-nfs: { condition: service_healthy }
    environment:
      OPENVPN_API_KEY: ${OPENVPN_API_KEY:-sandbox-vpn-key-2026}
      OPENVPN_API_BIND: 0.0.0.0
      OPENVPN_API_PORT: 8080
      OPENVPN_PUBLIC_HOST: 146.164.147.6
      OPENVPN_VOLUME_DIR: /mnt/market_place/volumes/openvpn
      OPENVPN_BACKUP_DIR: /mnt/market_place/backups/openvpn
      SANDBOX_NFS_MODE: ${SANDBOX_NFS_MODE:-auto}
    ports:
      - "8080:8080"
    volumes:
      - sandbox_market_place:/mnt/market_place
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.6
    healthcheck:
      test: ["CMD", "curl", "-fsS", "http://127.0.0.1:8080/health"]
      interval: 5s
      timeout: 3s
      retries: 20

  sandbox-node:
    build:
      context: ..
      dockerfile: sandbox/images/node/Dockerfile
    container_name: sandbox-node
    hostname: caloba10
    cap_add: [SYS_ADMIN]
    depends_on:
      sandbox-slurm: { condition: service_healthy }
    environment:
      SLURM_INSTALL_MODE: ${SLURM_INSTALL_MODE:-build}
      SANDBOX_NFS_MODE: ${SANDBOX_NFS_MODE:-auto}
    volumes:
      - sandbox_market_place:/mnt/market_place
      - sandbox_homes:/home
      - sandbox_projects:/mnt/shared/storage03/projects
      - ./config/nslcd.conf:/etc/nslcd.conf:ro
      - ./config/krb5.conf:/etc/krb5.conf:ro
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.10

  sandbox-bastion:
    build:
      context: ..
      dockerfile: sandbox/images/bastion/Dockerfile
    container_name: sandbox-bastion
    hostname: login-server
    cap_add: [SYS_ADMIN]
    depends_on:
      sandbox-slurm: { condition: service_healthy }
    environment:
      SLURM_INSTALL_MODE: ${SLURM_INSTALL_MODE:-build}
      SANDBOX_NFS_MODE: ${SANDBOX_NFS_MODE:-auto}
    ports:
      - "2222:22"
    volumes:
      - sandbox_market_place:/mnt/market_place
      - sandbox_homes:/home
      - sandbox_projects:/mnt/shared/storage03/projects
      - ./config/nslcd.conf:/etc/nslcd.conf:ro
      - ./config/krb5.conf:/etc/krb5.conf:ro
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.41

  sandbox-mailpit:
    image: axllent/mailpit:latest
    container_name: sandbox-mailpit
    hostname: mailpit
    ports:
      - "8025:8025"
      - "1025:1025"
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.25

  sandbox-client:
    build:
      context: ..
      dockerfile: sandbox/images/client/Dockerfile
    container_name: sandbox-client
    hostname: client
    cap_add: [SYS_ADMIN]
    depends_on:
      sandbox-ns: { condition: service_healthy }
      sandbox-auth: { condition: service_healthy }
      sandbox-vpn: { condition: service_healthy }
      sandbox-slurm: { condition: service_healthy }
    environment:
      DOMAIN_API_URL: http://172.28.147.2:8082
      DOMAIN_API_KEY: ${DOMAIN_API_KEY:-sandbox-domain-key-2026}
      AUTH_API_URL: http://172.28.147.3:8081
      AUTH_API_KEY: ${AUTH_API_KEY:-sandbox-auth-key-2026}
      OPENVPN_API_URL: http://172.28.147.6:8080
      OPENVPN_API_KEY: ${OPENVPN_API_KEY:-sandbox-vpn-key-2026}
      SANDBOX_BASTION_HOST: 172.28.147.41
      SANDBOX_NS_IP: 172.28.147.2
      SANDBOX_AUTH_IP: 172.28.147.3
      SANDBOX_NFS_MODE: ${SANDBOX_NFS_MODE:-auto}
    volumes:
      - sandbox_market_place:/mnt/market_place
      - sandbox_homes:/home
      - sandbox_projects:/mnt/shared/storage03/projects
      - ./config/krb5.conf:/etc/krb5.conf:ro
      - ./tests:/workspace/tests:ro
    networks:
      lps-sandbox:
        ipv4_address: 172.28.147.50
```

---

## 7. `sandbox/Makefile` (Próprio da Sandbox) + Delegação no `datacenter/Makefile`

Dentro de `datacenter/sandbox/Makefile`:

```makefile
SHELL := /bin/bash
.DEFAULT_GOAL := help

COMPOSE := docker compose -f docker-compose.yaml --env-file .env

.PHONY: help build-slurm up up-fast down reset status logs test shell ssh-bastion slurm-status clean

help:
	@echo "=============================================================================="
	@echo "🧪 LPS / UFRJ — Datacenter Sandbox (Mini-Caloba HPC Cluster in Docker)"
	@echo "=============================================================================="
	@echo "🔨 SLURM Build (once, cached in /mnt/market_place/slurm_build):"
	@echo "  make build-slurm      Compile SLURM 24.11.1 .deb into sandbox NFS slurm_build"
	@echo ""
	@echo "🚀 Lifecycle:"
	@echo "  make up               Build & start all 9 sandbox services (uses compiled .deb if present)"
	@echo "  make up-fast          Start immediately using Debian APT SLURM packages (skip compilation)"
	@echo "  make status           Show containers, REST /health (:8080/:8081/:8082) & SLURM sinfo"
	@echo "  make logs             Follow logs from all sandbox containers"
	@echo "  make down             Stop and remove containers (preserves cached slurm_build volume)"
	@echo "  make reset            Destroy ALL state volumes (LDAP/KRB/Zones/PKI) and recreate clean"
	@echo ""
	@echo "🧪 Validation & Interactive Access:"
	@echo "  make test             Run full E2E pytest suite inside sandbox-client"
	@echo "  make shell            Open bash inside sandbox-client (domain-dns, auth-user, vpn-user)"
	@echo "  make slurm-status     Inspect SLURM nodes & queue inside sandbox-slurm"
	@echo "  make ssh-bastion      Print SSH login hint (ssh -p 2222 <user>@localhost)"
	@echo "=============================================================================="

build-slurm:
	@echo "🔨 Compiling SLURM 24.11.1 into sandbox NFS volume (/mnt/market_place/slurm_build)..."
	@$(COMPOSE) --profile builder build sandbox-slurm-builder
	@$(COMPOSE) --profile builder run --rm sandbox-slurm-builder

up:
	@$(COMPOSE) up -d --build
	@$(MAKE) --no-print-directory status

up-fast:
	@SLURM_INSTALL_MODE=apt $(COMPOSE) up -d --build
	@$(MAKE) --no-print-directory status

down:
	@$(COMPOSE) down

reset:
	@$(COMPOSE) down -v
	@$(COMPOSE) up -d --build

status:
	@$(COMPOSE) ps
	@echo ""
	@echo "--- REST APIs /health ---"
	@echo -n "  [8080] openvpn-api : "; curl -fsS http://127.0.0.1:8080/health || echo "DOWN"
	@echo ""
	@echo -n "  [8081] auth-api    : "; curl -fsS http://127.0.0.1:8081/health || echo "DOWN"
	@echo ""
	@echo -n "  [8082] domain-api  : "; curl -fsS http://127.0.0.1:8082/health || echo "DOWN"
	@echo ""
	@echo "--- SLURM Cluster (sinfo) ---"
	@docker exec sandbox-slurm sinfo 2>/dev/null || echo "  SLURM starting..."

logs:
	@$(COMPOSE) logs -f

test:
	@docker exec sandbox-client pytest -v /workspace/tests/test_e2e_sandbox.py

shell:
	@docker exec -it sandbox-client bash

slurm-status:
	@docker exec sandbox-slurm sinfo -Nl
	@docker exec sandbox-slurm squeue

ssh-bastion:
	@echo "Connect via: ssh -p 2222 <first.lastname>@localhost"
```

E no `datacenter/Makefile` raiz, adicionamos atalhos limpos delegando diretamente com `$(MAKE) -C sandbox ...`:
`make sandbox-build-slurm`, `make sandbox-up`, `make sandbox-up-fast`, `make sandbox-status`, `make sandbox-test`, `make sandbox-shell`, `make sandbox-logs`, `make sandbox-reset`, `make sandbox-down`.

---

## 8. Suíte E2E Real (`sandbox/tests/test_e2e_sandbox.py`)

Exemplo dos testes integrados que `make test` executará dentro do `sandbox-client` usando os **3 SDKs oficiais** (`DomainAPIClient`, `AuthAPIClient`, `OpenVPNClient`) + ferramentas reais (`dig`, `ldapsearch`, `kinit`, `sshpass`/`ssh`, `srun`/`sbatch`):

```python
import os
import subprocess
from pathlib import Path

from auth_api import AuthAPIClient
from domain_api import DomainAPIClient
from openvpn_api import OpenVPNClient


def test_nfs_shared_storage() -> None:
    marker = Path("/mnt/market_place/sandbox_e2e_probe.txt")
    marker.write_text("hello-nfs-sandbox\n", encoding="utf-8")
    assert marker.read_text(encoding="utf-8").strip() == "hello-nfs-sandbox"
    marker.unlink()


def test_domain_stage_commit_dig_and_rollback() -> None:
    with DomainAPIClient.from_env() as dns:
        dns.create_record(name="sandbox-e2e", value="146.164.147.250", sync_ptr=True, auto_commit=False)
        changes = dns.get_changes()
        assert "db.lps.ufrj.br" in changes.diffs
        assert "db.147.164.146" in changes.diffs
        assert dns.validate_changes().valid is True

        commit = dns.commit_changes("E2E add sandbox-e2e", author="pytest")
        assert commit.reloaded is True

        # Real dig query against BIND9 on sandbox-ns
        dig_a = subprocess.run(
            ["dig", "+short", f"@{os.environ['SANDBOX_NS_IP']}", "sandbox-e2e.lps.ufrj.br", "A"],
            capture_output=True, text=True, check=True,
        )
        assert dig_a.stdout.strip() == "146.164.147.250"

        # Rollback and verify NXDOMAIN
        dns.rollback_revision(commit.revision.rev_id, author="pytest")
        dig_after = subprocess.run(
            ["dig", "+short", f"@{os.environ['SANDBOX_NS_IP']}", "sandbox-e2e.lps.ufrj.br", "A"],
            capture_output=True, text=True, check=True,
        )
        assert dig_after.stdout.strip() == ""


def test_full_researcher_lifecycle_auth_vpn_bastion_slurm() -> None:
    uid = "maria.silva"
    with AuthAPIClient.from_env() as auth, OpenVPNClient.from_env() as vpn:
        # 1. Provision LDAP + Kerberos (need_change=False for automated SSH test)
        user = auth.create_user(
            username=uid,
            first_name="Maria",
            last_name="Silva",
            mail="maria.silva@lps.ufrj.br",
            primary_group="lps",
            extra_groups=["atlas"],
            need_change=False,
        )
        pw = user.temporary_password
        assert user.uid_number >= 10000 and pw

        # 2. Verify live LDAP entry & Kerberos authentication
        verify = auth.verify_credentials(uid, pw)
        assert verify.authenticated is True

        # 3. Issue OpenVPN .ovpn certificate
        ovpn = vpn.create_client(uid)
        assert "<cert>" in ovpn.ovpn_content and ovpn.password

        # 4. Real SSH login to sandbox-bastion + SLURM srun on caloba10 + shared NFS /home!
        ssh_cmd = [
            "sshpass", "-p", pw, "ssh",
            "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null",
            f"{uid}@{os.environ['SANDBOX_BASTION_HOST']}",
            "id && sinfo -h && srun -N1 hostname && srun -N1 sh -c 'echo ok > ~/slurm_job.out' && cat ~/slurm_job.out",
        ]
        res = subprocess.run(ssh_cmd, capture_output=True, text=True, timeout=30)
        assert res.returncode == 0, res.stderr
        assert "caloba10" in res.stdout
        assert "ok" in res.stdout

        # 5. Lock user -> SSH login to bastion MUST fail immediately
        auth.lock_user(uid)
        locked_ssh = subprocess.run(
            [
                "sshpass", "-p", pw, "ssh",
                "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null",
                f"{uid}@{os.environ['SANDBOX_BASTION_HOST']}", "true",
            ],
            capture_output=True, text=True, timeout=15,
        )
        assert locked_ssh.returncode != 0

        # 6. Trigger backups to shared NFS & clean up
        assert auth.create_backup(sync_to_nfs=True).nfs_synced is True
        vpn.revoke_client(uid, remove_files=True)
        auth.delete_user(uid)
```

---

## 9. Conteúdo Planejado para `sandbox/README.md`

O `sandbox/README.md` servirá como guia prático passo a passo para qualquer membro da equipe:
1. **Pré-requisitos:** Docker Desktop / Docker Engine + Compose v2 + `make`.
2. **Guia Rápido em 3 Passos:**
   - Passo 1 (opcional / 1ª vez): `cd sandbox && make build-slurm` (compila SLURM `24.11.1` no volume `slurm_build`; ou pule usando `make up-fast`).
   - Passo 2: `make up` + `make status`.
   - Passo 3: `make test` (valida NFS + DNS + Auth + VPN + SSH Bastion + SLURM `srun`/`sbatch`).
3. **Tabela de Referência Rápida:** IPs (`172.28.147.*`), URLs Swagger (`:8080/docs`, `:8081/docs`, `:8082/docs`), Mailpit (`:8025`), SSH Bastion (`localhost:2222`) e chaves de sandbox.
4. **Roteiros Manuais Interativos:**
   - Como criar um usuário no `sandbox-client` (`auth-user create ...`), logar no bastion pelo seu terminal (`ssh -p 2222 maria.silva@localhost`), rodar `sinfo` / `srun` / `sbatch` e inspecionar os arquivos gerados no NFS.
   - Como testar DNS transacional (`domain-dns add --stage` → `changes` → `commit` → `dig` → `rollback`).
   - Como conectar o futuro **`apps/membership`** à sandbox (valores exatos para colar na aba **Admin → Integrações**).
5. **Troubleshooting:** permissões NFSv4 no macOS Docker Desktop vs Linux, fallback `SANDBOX_NFS_MODE=volume`, limpeza de cache `make reset`, e troca para zonas de produção (`SANDBOX_ZONES_DIR=../services/domain/files/bind/zones`).
