# ==============================================================================
# LPS / UFRJ - Datacenter Umbrella Repository Makefile
# Manages all 11 cluster Git submodules + centralized documentation
# ==============================================================================
.DEFAULT_GOAL := help

SHELL := /bin/bash
SYNC_SCRIPT := scripts/git_sync.sh

C_RESET  := \033[0m
C_BLUE   := \033[34m
C_CYAN   := \033[36m
C_YELLOW := \033[33m

.PHONY: help init status pull push sync exec sandbox-build-slurm sandbox-up sandbox-up-fast sandbox-down sandbox-reset sandbox-status sandbox-logs sandbox-test sandbox-shell

help: ## Display this help menu
	@echo "=============================================================================="
	@echo "🏛️  LPS / UFRJ — Caloba Cluster & Datacenter Umbrella Repository"
	@echo "=============================================================================="
	@echo "🔄 Multi-Repository Git Submodule Operations:"
	@printf "  $(C_CYAN)%-12s$(C_RESET) %s\n" "init" "Clone/init all 11 submodules and attach to 'main' (no detached HEAD)"
	@printf "  $(C_CYAN)%-12s$(C_RESET) %s\n" "status" "Show branch, dirty tree, and ahead/behind status for all repos"
	@printf "  $(C_BLUE)%-12s$(C_RESET) %s\n" "pull" "Pull datacenter + all submodules safely (--rebase)"
	@printf "  $(C_BLUE)%-12s$(C_RESET) %s\n" "push" "Push all submodules first, then sync & push datacenter pointers"
	@printf "  $(C_BLUE)%-12s$(C_RESET) %s\n" "sync" "Full cycle: pull all submodules + sync & push datacenter pointers"
	@printf "  $(C_YELLOW)%-12s$(C_RESET) %s\n" "exec" "Run command across all submodules (e.g. make exec CMD='git log -1 --oneline')"
	@echo ""
	@echo "💡 Useful Push Options:"
	@echo "  make push MSG=\"feat: update configs\"   # Auto-commit dirty submodules + push all"
	@echo "  make push DRY_RUN=1                     # Preview what would be pushed"
	@echo "  make sync PUSH=0                        # Pull all without pushing root pointers"
	@echo ""
	@echo "🧪 Local Mini-Caloba Sandbox (sandbox/):"
	@printf "  $(C_CYAN)%-22s$(C_RESET) %s\n" "sandbox-build-slurm" "Compile SLURM 24.11.1 .deb into sandbox NFS slurm_build"
	@printf "  $(C_CYAN)%-22s$(C_RESET) %s\n" "sandbox-up" "Start all 9 sandbox services (NFS, DNS, Auth, VPN, SLURM, Node, Bastion)"
	@printf "  $(C_CYAN)%-22s$(C_RESET) %s\n" "sandbox-up-fast" "Start sandbox using Debian APT SLURM (skip compilation)"
	@printf "  $(C_BLUE)%-22s$(C_RESET) %s\n" "sandbox-status" "Show sandbox containers, API /health & SLURM sinfo"
	@printf "  $(C_BLUE)%-22s$(C_RESET) %s\n" "sandbox-test" "Run full E2E pytest suite inside sandbox-client"
	@printf "  $(C_BLUE)%-22s$(C_RESET) %s\n" "sandbox-shell" "Open admin bash inside sandbox-client"
	@printf "  $(C_BLUE)%-22s$(C_RESET) %s\n" "sandbox-down" "Stop sandbox containers (keeps cached volumes)"
	@printf "  $(C_BLUE)%-22s$(C_RESET) %s\n" "sandbox-reset" "Wipe all sandbox volumes and recreate fresh"
	@echo "=============================================================================="

init: ## Initialize all submodules on main branch
	@bash $(SYNC_SCRIPT) init

status: ## Show status across datacenter and all submodules
	@bash $(SYNC_SCRIPT) status

pull: ## Pull datacenter root and all submodules
	@bash $(SYNC_SCRIPT) pull

push: ## Push submodules and sync datacenter pointers (optional: MSG="..." DRY_RUN=1)
	@MSG="$(MSG)" AUTO_COMMIT="$(AUTO_COMMIT)" DRY_RUN="$(DRY_RUN)" bash $(SYNC_SCRIPT) push

sync: ## Pull all repos and sync submodule pointers (optional: PUSH=0)
	@PUSH="$(if $(PUSH),$(PUSH),1)" MSG="$(MSG)" DRY_RUN="$(DRY_RUN)" bash $(SYNC_SCRIPT) sync

exec: ## Run a shell command in every submodule (CMD="...")
	@bash $(SYNC_SCRIPT) exec "$(CMD)"

sandbox-build-slurm:
	@$(MAKE) -C sandbox build-slurm

sandbox-up:
	@$(MAKE) -C sandbox up

sandbox-up-fast:
	@$(MAKE) -C sandbox up-fast

sandbox-down:
	@$(MAKE) -C sandbox down

sandbox-reset:
	@$(MAKE) -C sandbox reset

sandbox-status:
	@$(MAKE) -C sandbox status

sandbox-logs:
	@$(MAKE) -C sandbox logs

sandbox-test:
	@$(MAKE) -C sandbox test

sandbox-shell:
	@$(MAKE) -C sandbox shell
