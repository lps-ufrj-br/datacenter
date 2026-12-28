# ==============================================================================
# LPS / UFRJ — Datacenter Sandbox Makefile (Mini-Caloba HPC Cluster in Docker)
# ==============================================================================
SHELL := /bin/bash
.DEFAULT_GOAL := help

COMPOSE := docker compose -f docker-compose.yaml --env-file .env

C_RESET  := \033[0m
C_GREEN  := \033[32m
C_BLUE   := \033[34m
C_PURPLE := \033[35m
C_CYAN   := \033[36m
C_YELLOW := \033[33m

.PHONY: help build-slurm up up-fast down reset status logs test test-power-outage shell slurm-status ssh-bastion

help: ## Display sandbox help menu
	@echo "=============================================================================="
	@echo "🧪 LPS / UFRJ — Datacenter Sandbox (Mini-Caloba HPC Cluster in Docker)"
	@echo "=============================================================================="
	@echo "🔨 SLURM Build (compile once, cached in /mnt/market_place/slurm_build):"
	@printf "  $(C_YELLOW)%-16s$(C_RESET) %s\n" "build-slurm" "Compile SLURM 24.11.1 .deb into sandbox NFS slurm_build volume"
	@echo ""
	@echo "🚀 Lifecycle:"
	@printf "  $(C_CYAN)%-16s$(C_RESET) %s\n" "up" "Build & start all 9 sandbox services (uses compiled .deb if present)"
	@printf "  $(C_CYAN)%-16s$(C_RESET) %s\n" "up-fast" "Start immediately using Debian APT SLURM packages (skip compilation)"
	@printf "  $(C_BLUE)%-16s$(C_RESET) %s\n" "status" "Show containers, REST APIs /health (:8080/:8081/:8082) & SLURM sinfo"
	@printf "  $(C_BLUE)%-16s$(C_RESET) %s\n" "logs" "Follow logs from all sandbox containers"
	@printf "  $(C_BLUE)%-16s$(C_RESET) %s\n" "down" "Stop and remove containers (preserves cached volumes)"
	@printf "  $(C_BLUE)%-16s$(C_RESET) %s\n" "reset" "Destroy ALL sandbox volumes (LDAP/KRB/Zones/PKI) and recreate clean"
	@echo ""
	@echo "🧪 Validation & Interactive Access:"
	@printf "  $(C_PURPLE)%-18s$(C_RESET) %s\n" "test" "Run full E2E pytest suite (NFS, DNS, Auth, VPN, SSH, SLURM, play tools update)"
	@printf "  $(C_PURPLE)%-18s$(C_RESET) %s\n" "test-power-outage" "Simulate power outage (NFS+controller down while node boots -> auto-recovery)"
	@printf "  $(C_GREEN)%-18s$(C_RESET) %s\n" "shell" "Open interactive bash inside sandbox-client (play, domain-dns, auth-user, vpn-user)"
	@printf "  $(C_GREEN)%-18s$(C_RESET) %s\n" "slurm-status" "Inspect SLURM compute node (caloba10) and job queue"
	@printf "  $(C_GREEN)%-18s$(C_RESET) %s\n" "ssh-bastion" "Print SSH connection command for sandbox-bastion (localhost:2222)"
	@echo ""
	@echo "🌐 Host URLs:"
	@echo "  • OpenVPN API  : http://localhost:8080/docs   (X-API-Key: sandbox-vpn-key-2026)"
	@echo "  • Auth API     : http://localhost:8081/docs   (X-API-Key: sandbox-auth-key-2026)"
	@echo "  • Domain API   : http://localhost:8082/docs   (X-API-Key: sandbox-domain-key-2026)"
	@echo "  • Mailpit Web  : http://localhost:8025        (SMTP: localhost:1025)"
	@echo "  • SSH Bastion  : ssh -p 2222 <first.last>@localhost"
	@echo "=============================================================================="

build-slurm: ## Compile SLURM 24.11.1 .deb into /mnt/market_place/slurm_build
	@echo "🔨 Compiling SLURM 24.11.1 into sandbox NFS volume (/mnt/market_place/slurm_build)..."
	@$(COMPOSE) --profile builder build sandbox-slurm-builder
	@$(COMPOSE) --profile builder run --rm sandbox-slurm-builder

up: ## Build and start all 9 sandbox services
	@$(COMPOSE) up -d --build
	@$(MAKE) --no-print-directory status

up-fast: ## Build and start using Debian APT SLURM (skip custom compilation)
	@SLURM_INSTALL_MODE=apt $(COMPOSE) up -d --build
	@$(MAKE) --no-print-directory status

down: ## Stop and remove containers (preserves volumes)
	@$(COMPOSE) down

reset: ## Destroy ALL sandbox state volumes and recreate from scratch
	@$(COMPOSE) down -v
	@$(COMPOSE) up -d --build
	@$(MAKE) --no-print-directory status

status: ## Show container status, API /health checks, and SLURM sinfo
	@$(COMPOSE) ps
	@echo ""
	@echo "--- REST APIs /health ---"
	@printf "  [8080] openvpn-api : "; curl -fsS http://127.0.0.1:8080/health 2>/dev/null || echo "DOWN / STARTING"
	@echo ""
	@printf "  [8081] auth-api    : "; curl -fsS http://127.0.0.1:8081/health 2>/dev/null || echo "DOWN / STARTING"
	@echo ""
	@printf "  [8082] domain-api  : "; curl -fsS http://127.0.0.1:8082/health 2>/dev/null || echo "DOWN / STARTING"
	@echo ""
	@echo "--- SLURM Cluster (sinfo) ---"
	@docker exec sandbox-slurm sinfo -Nl 2>/dev/null || echo "  SLURM starting..."

logs: ## Follow logs from all containers
	@$(COMPOSE) logs -f

test: ## Run full end-to-end pytest suite inside sandbox-client
	@docker exec sandbox-client pytest -v /workspace/tests/test_e2e_sandbox.py

test-power-outage: ## Simulate power outage: stop NFS+controller, reboot caloba10 offline, bring infra back & verify auto-recovery
	@echo "⚡ [1/4] Applying local slurm.conf via 'play tools update worknode'..."
	@docker exec sandbox-client play tools update worknode
	@echo "🔌 [2/4] Simulating power outage: stopping sandbox-nfs and sandbox-slurm..."
	@docker stop sandbox-nfs sandbox-slurm >/dev/null
	@echo "🖥️  [3/4] Booting sandbox-node (caloba10) BEFORE NFS and controller are back..."
	@docker restart sandbox-node >/dev/null
	@sleep 3
	@docker exec sandbox-node test -s /etc/slurm/slurm.conf && ! docker exec sandbox-node test -L /etc/slurm/slurm.conf
	@echo "   ✅ caloba10 kept local /etc/slurm/slurm.conf intact while NFS was offline!"
	@echo "🔋 [4/4] Power restored: starting sandbox-nfs and sandbox-slurm and waiting for auto-recovery (no play slurm restart!)..."
	@docker start sandbox-nfs sandbox-slurm >/dev/null
	@for i in $$(seq 1 25); do \
		if docker exec sandbox-slurm sinfo -h -o "%n %T" 2>/dev/null | grep -q "caloba10 idle"; then \
			break; \
		fi; \
		sleep 2; \
	done
	@docker exec sandbox-slurm sinfo -Nl
	@docker exec sandbox-slurm sinfo -h -o "%n %T" | grep -q "caloba10 idle"
	@OUT=$$(docker exec sandbox-bastion su -s /bin/bash cluster -c "srun -N1 --time=00:01:00 hostname"); \
	echo "   ✅ Auto-recovered! srun -N1 hostname -> $$OUT"; \
	test "$$OUT" = "caloba10"

shell: ## Open interactive shell inside sandbox-client
	@docker exec -it sandbox-client bash

slurm-status: ## Inspect SLURM cluster nodes and queue
	@docker exec sandbox-slurm sinfo -Nl
	@docker exec sandbox-slurm squeue

ssh-bastion: ## Print SSH connection command to sandbox-bastion
	@echo "Connect directly using pre-seeded accounts (password: sandbox1234):"
	@echo "  ssh -p 2222 cluster@localhost"
	@echo "  ssh -p 2222 joao.pinto@localhost"
