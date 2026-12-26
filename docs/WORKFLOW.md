# Git Submodules Workflow Guide (`WORKFLOW.md`)

This repository uses **relative Git Submodule URLs** (`../<repo>.git`) with `branch = main` in [`.gitmodules`](../.gitmodules) and an automated synchronization helper ([`scripts/git_sync.sh`](../scripts/git_sync.sh)) wrapped by the root [`Makefile`](../Makefile).

- Cloned `datacenter` over **HTTPS**? All 11 submodules automatically use **HTTPS**.
- Cloned `datacenter` over **SSH** (`git@github.com:lps-ufrj-br/datacenter.git`)? All 11 submodules automatically use **SSH**.

---

## 1. First-Time Clone & Setup

```bash
git clone --recurse-submodules https://github.com/lps-ufrj-br/datacenter.git
cd datacenter
make init
```

`make init` initializes every submodule and explicitly checks out `main` in each one so you are **never left in a `detached HEAD` state**.

---

## 2. Daily Commands

### Inspect Everything (`make status`)
```bash
make status
```
Prints a consolidated table across `datacenter` and all 11 submodules showing current branch, clean/dirty working tree, commits ahead/behind `origin/main`, and current commit SHA.

### Pull All Repositories (`make pull`)
```bash
make pull
```
1. Pulls `datacenter` root (`--rebase`, skipped safely if root is dirty).
2. Runs `git submodule sync --recursive` and `git submodule update --init --recursive`.
3. For each clean submodule, attaches to `main` and runs `git pull --rebase origin main`.
4. Submodules with local uncommitted changes are **skipped with a warning** (never overwritten).

### Push Submodules & Sync Umbrella Pointers (`make push`)
Always pushes submodules **before** committing/pushing pointers in `datacenter` so the umbrella repo never references an unpushed commit!

**Workflow A — You already committed inside the edited submodule(s):**
```bash
cd services/openvpn && git add -A && git commit -m "fix: tighten healthcheck"
cd ../..
make push
```

**Workflow B — Auto-commit dirty submodules + root and push everything in one command:**
```bash
# Preview first (optional)
make push DRY_RUN=1

# Commit across all dirty repos with one message, push submodules, then sync & push datacenter
make push MSG="feat: update debian 13 configs"
```

### Full Pull + Pointer Sync (`make sync`)
```bash
# Pull all submodules and push updated pointers in datacenter
make sync

# Pull all submodules without pushing datacenter pointers yet
make sync PUSH=0
```

### Run an Arbitrary Command Across All 11 Submodules (`make exec`)
```bash
make exec CMD="git log -1 --oneline"
make exec CMD="git status -sb"
```

---

## 3. Adding a New Submodule in the Future

Use a relative URL (`../<repo>.git`) and `-b main` so HTTPS/SSH inheritance keeps working:

```bash
git submodule add -b main ../<new-repo>.git services/<new-repo>
make status
```

Then document the new module in [`README.md`](../README.md), [`docs/INVENTORY.md`](INVENTORY.md), and [`docs/ARCHITECTURE.md`](ARCHITECTURE.md).

---

## 4. Service API SDK Standard (`server/` + `api/`)

Infrastructure services that expose a FastAPI REST control plane (`services/openvpn`, `services/authenticator`, and future `domain` / `slurmcontrol` APIs) follow a symmetric two-folder convention inside the service repository:

```text
services/<service>/
├── server/   # FastAPI REST service (Docker or native systemd) + unit tests
└── api/      # Installable Python SDK (pyproject.toml) + Typer/Rich CLIs
```

### Rule: Never Copy SDK Code Into Consumer Apps
Applications such as `apps/membership` or `apps/datacenter_api` **must never copy-paste** client files from `services/*/api/`. Keep each SDK in its owning service repository (*Single Source of Truth*) so endpoint changes and SDK updates ship in the same commit.

### Consuming Service SDKs
- **Release / Docker builds (`requirements.txt`):** pin each service SDK to a Git tag using `#subdirectory=api` (or a GitHub Release `.whl`):
  ```text
  lps-auth-api    @ git+https://github.com/lps-ufrj-br/authenticator.git@v1.0.0#subdirectory=api
  lps-openvpn-api @ git+https://github.com/lps-ufrj-br/openvpn.git@v1.0.0#subdirectory=api
  ```
- **Local development inside `datacenter/`:** override with editable installs against the local submodules so changes can be tested immediately before pushing:
  ```bash
  pip install -e services/authenticator/api -e services/openvpn/api
  ```
- **Tagging a new SDK release:** after pushing tested changes in a service submodule, tag it semantically:
  ```bash
  cd services/authenticator
  git tag v1.0.0 && git push origin v1.0.0
  ```
