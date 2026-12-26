#!/usr/bin/env bash
# ==============================================================================
# LPS / UFRJ - scripts/git_sync.sh
# Safe multi-repository Git Submodule orchestrator for `datacenter`
# Supports: init | status | pull | push | sync | exec
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
cd "${ROOT_DIR}"

C_RESET="\033[0m"
C_BOLD="\033[1m"
C_RED="\033[31m"
C_GREEN="\033[32m"
C_YELLOW="\033[33m"
C_BLUE="\033[34m"
C_CYAN="\033[36m"
C_DIM="\033[2m"

submodules_list() {
    if [ ! -f .gitmodules ]; then
        return 0
    fi
    git config --file .gitmodules --get-regexp '^submodule\..*\.path$' | awk '{print $2}'
}

submodule_branch() {
    local sm_path="$1"
    local name
    name="$(git config --file .gitmodules --get-regexp '^submodule\..*\.path$' | awk -v p="$sm_path" '$2 == p {sub(/^submodule\./,"",$1); sub(/\.path$/,"",$1); print $1; exit}')"
    local br
    br="$(git config --file .gitmodules --get "submodule.${name}.branch" 2>/dev/null || true)"
    echo "${br:-main}"
}

has_head_commit() {
    local repo_dir="$1"
    git -C "${repo_dir}" rev-parse --verify HEAD >/dev/null 2>&1
}

is_dirty() {
    local repo_dir="$1"
    [ -n "$(git -C "${repo_dir}" status --porcelain 2>/dev/null)" ]
}

ahead_behind() {
    local repo_dir="$1"
    local br="$2"
    if ! git -C "${repo_dir}" rev-parse --verify "origin/${br}" >/dev/null 2>&1; then
        echo "0 0"
        return 0
    fi
    git -C "${repo_dir}" rev-list --left-right --count "HEAD...origin/${br}" 2>/dev/null || echo "0 0"
}

cmd_init() {
    echo -e "${C_CYAN}${C_BOLD}🔄 Initializing and attaching all submodules to their tracking branches...${C_RESET}"
    git submodule sync --recursive
    git submodule update --init --recursive
    while IFS= read -r sm; do
        [ -n "$sm" ] || continue
        local br
        br="$(submodule_branch "$sm")"
        if [ -d "$sm/.git" ] || [ -f "$sm/.git" ]; then
            git -C "$sm" fetch origin "$br" --quiet || true
            git -C "$sm" checkout "$br" --quiet 2>/dev/null || git -C "$sm" checkout -b "$br" "origin/$br" --quiet || true
            echo -e "  ${C_GREEN}✔${C_RESET} ${sm} -> branch ${C_CYAN}${br}${C_RESET}"
        fi
    done < <(submodules_list)
    echo -e "${C_GREEN}✅ All submodules initialized on tracking branches (no detached HEAD).${C_RESET}"
}

cmd_status() {
    echo -e "${C_CYAN}${C_BOLD}📊 LPS Datacenter Umbrella & Submodules Status${C_RESET}"
    printf "${C_BOLD}%-26s %-12s %-10s %-14s %-s${C_RESET}\n" "REPOSITORY" "BRANCH" "TREE" "SYNC (↑/↓)" "COMMIT"
    echo "--------------------------------------------------------------------------------"

    print_row() {
        local label="$1"
        local dir="$2"
        local target_br="$3"
        if [ ! -e "$dir/.git" ]; then
            printf "%-26s %-12s ${C_YELLOW}%-10s${C_RESET} %-14s %-s\n" "$label" "-" "uninit" "-" "(run: make init)"
            return
        fi
        local cur_br="no-commit"
        local short_sha="-------"
        if has_head_commit "$dir"; then
            cur_br="$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "HEAD")"
            short_sha="$(git -C "$dir" rev-parse --short HEAD 2>/dev/null || echo "-------")"
        fi
        local tree_state="clean"
        local tree_color="$C_GREEN"
        if is_dirty "$dir"; then
            tree_state="dirty"
            tree_color="$C_YELLOW"
        fi
        local ab="0 0"
        if has_head_commit "$dir"; then
            ab="$(ahead_behind "$dir" "$target_br")"
        fi
        local ahead behind
        ahead="$(echo "$ab" | awk '{print $1}')"
        behind="$(echo "$ab" | awk '{print $2}')"
        local sync_str="↑${ahead} ↓${behind}"
        local sync_color="$C_GREEN"
        if [ "$ahead" -gt 0 ] || [ "$behind" -gt 0 ]; then
            sync_color="$C_YELLOW"
        fi
        printf "%-26s %-12s ${tree_color}%-10s${C_RESET} ${sync_color}%-14s${C_RESET} ${C_DIM}%s${C_RESET}\n" \
            "$label" "$cur_br" "$tree_state" "$sync_str" "$short_sha"
    }

    print_row "datacenter (root)" "." "main"
    while IFS= read -r sm; do
        [ -n "$sm" ] || continue
        local br
        br="$(submodule_branch "$sm")"
        print_row "$sm" "$sm" "$br"
    done < <(submodules_list)
}

cmd_pull() {
    echo -e "${C_CYAN}${C_BOLD}⬇️  Pulling datacenter root and all submodules...${C_RESET}"
    if has_head_commit "." && git remote get-url origin >/dev/null 2>&1; then
        if is_dirty "."; then
            echo -e "  ${C_YELLOW}⚠️  datacenter root has uncommitted changes — skipping root pull (commit or stash first).${C_RESET}"
        else
            git pull --rebase --autostash origin main 2>/dev/null || echo -e "  ${C_YELLOW}⚠️  Root pull skipped (origin/main not pushed yet or diverged).${C_RESET}"
        fi
    fi

    git submodule sync --recursive
    git submodule update --init --recursive

    local skipped=0
    local updated=0
    while IFS= read -r sm; do
        [ -n "$sm" ] || continue
        local br
        br="$(submodule_branch "$sm")"
        if [ ! -e "$sm/.git" ]; then
            echo -e "  ${C_YELLOW}⚠️  ${sm}: not initialized (run make init)${C_RESET}"
            skipped=$((skipped + 1))
            continue
        fi
        if is_dirty "$sm"; then
            echo -e "  ${C_YELLOW}⚠️  ${sm}: dirty working tree — skipped to protect local edits.${C_RESET}"
            skipped=$((skipped + 1))
            continue
        fi
        git -C "$sm" fetch origin "$br" --quiet || true
        git -C "$sm" checkout "$br" --quiet 2>/dev/null || git -C "$sm" checkout -b "$br" "origin/$br" --quiet || true
        if git -C "$sm" pull --rebase origin "$br" --quiet; then
            echo -e "  ${C_GREEN}✔${C_RESET} ${sm} (${br}) up to date"
            updated=$((updated + 1))
        else
            echo -e "  ${C_RED}✖${C_RESET} ${sm}: pull failed (resolve conflicts manually)"
            skipped=$((skipped + 1))
        fi
    done < <(submodules_list)

    echo ""
    echo -e "${C_GREEN}✅ Pull finished (${updated} updated, ${skipped} skipped).${C_RESET}"
    if [ -n "$(git status --porcelain --ignore-submodules=untracked 2>/dev/null)" ]; then
        echo -e "${C_BLUE}ℹ️  Submodule pointers changed in datacenter root. Run 'make status' or 'make push' to sync pointers.${C_RESET}"
    fi
}

cmd_push() {
    local commit_msg="${MSG:-}"
    local auto_commit="${AUTO_COMMIT:-0}"
    local dry_run="${DRY_RUN:-0}"

    if [ -n "$commit_msg" ]; then
        auto_commit="1"
    fi

    echo -e "${C_CYAN}${C_BOLD}⬆️  Pushing submodules first, then syncing datacenter pointers...${C_RESET}"

    local failed=0
    local dirty_blocked=0
    local pushed_submodules=0

    # 1. Push every submodule that has commits (or commit+push when MSG is provided)
    while IFS= read -r sm; do
        [ -n "$sm" ] || continue
        local br
        br="$(submodule_branch "$sm")"
        if [ ! -e "$sm/.git" ]; then
            continue
        fi

        local cur_br
        cur_br="$(git -C "$sm" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "HEAD")"
        if [ "$cur_br" = "HEAD" ]; then
            echo -e "  ${C_YELLOW}⚠️  ${sm} is on detached HEAD — checking out ${br}...${C_RESET}"
            git -C "$sm" checkout "$br" || { failed=1; continue; }
            cur_br="$br"
        fi

        if is_dirty "$sm"; then
            if [ "$auto_commit" = "1" ]; then
                if [ "$dry_run" = "1" ]; then
                    echo -e "  ${C_BLUE}[dry-run]${C_RESET} ${sm}: would commit all changes with '${commit_msg}' and push origin ${cur_br}"
                    continue
                fi
                git -C "$sm" add -A
                git -C "$sm" commit -m "${commit_msg}"
                echo -e "  ${C_CYAN}+${C_RESET} ${sm}: committed local changes"
            else
                echo -e "  ${C_YELLOW}⚠️  ${sm}: has uncommitted changes! Commit inside ${sm} OR run: make push MSG=\"your commit message\"${C_RESET}"
                dirty_blocked=$((dirty_blocked + 1))
                continue
            fi
        fi

        git -C "$sm" fetch origin "$cur_br" --quiet || true
        local ab ahead behind
        ab="$(ahead_behind "$sm" "$cur_br")"
        ahead="$(echo "$ab" | awk '{print $1}')"
        behind="$(echo "$ab" | awk '{print $2}')"

        if [ "$behind" -gt 0 ]; then
            echo -e "  ${C_RED}✖${C_RESET} ${sm}: behind origin/${cur_br} by ${behind} commit(s). Run 'make pull' first."
            failed=1
            continue
        fi

        if [ "$ahead" -gt 0 ]; then
            if [ "$dry_run" = "1" ]; then
                echo -e "  ${C_BLUE}[dry-run]${C_RESET} ${sm}: would push ${ahead} commit(s) to origin/${cur_br}"
            else
                if git -C "$sm" push origin "$cur_br"; then
                    echo -e "  ${C_GREEN}✔${C_RESET} ${sm}: pushed ${ahead} commit(s) to origin/${cur_br}"
                    pushed_submodules=$((pushed_submodules + 1))
                else
                    echo -e "  ${C_RED}✖${C_RESET} ${sm}: git push failed!"
                    failed=1
                fi
            fi
        fi
    done < <(submodules_list)

    if [ "$failed" -ne 0 ] || [ "$dirty_blocked" -ne 0 ]; then
        echo -e "${C_RED}❌ Aborting datacenter root push so no unpushed submodule pointers are committed.${C_RESET}"
        exit 1
    fi

    # 2. Stage updated submodule pointers (and root edits if auto_commit=1) in datacenter root
    if [ "$dry_run" = "1" ]; then
        echo -e "${C_BLUE}[dry-run]${C_RESET} datacenter root status:"
        git status -sb
        exit 0
    fi

    if [ "$auto_commit" = "1" ]; then
        git add -A
    else
        # Always stage submodule pointer updates safely
        while IFS= read -r sm; do
            [ -n "$sm" ] || continue
            git add "$sm" 2>/dev/null || true
        done < <(submodules_list)
    fi

    if ! git diff --cached --quiet; then
        local root_msg="${commit_msg:-chore(submodules): sync submodule pointers}"
        git commit -m "${root_msg}"
        echo -e "  ${C_CYAN}+${C_RESET} datacenter (root): committed '${root_msg}'"
    fi

    if has_head_commit "."; then
        local root_br
        root_br="$(git rev-parse --abbrev-ref HEAD)"
        git fetch origin "$root_br" --quiet 2>/dev/null || true
        local root_ab root_ahead
        root_ab="$(ahead_behind "." "$root_br")"
        root_ahead="$(echo "$root_ab" | awk '{print $1}')"
        if [ "$root_ahead" -gt 0 ] || ! git rev-parse --verify "origin/${root_br}" >/dev/null 2>&1; then
            git push -u origin "$root_br"
            echo -e "  ${C_GREEN}✔${C_RESET} datacenter (root): pushed to origin/${root_br}"
        else
            echo -e "  ${C_GREEN}✔${C_RESET} datacenter (root): already up to date with origin/${root_br}"
        fi
    fi

    echo -e "${C_GREEN}✅ Push complete (${pushed_submodules} submodule(s) pushed + datacenter synced).${C_RESET}"
}

cmd_sync() {
    cmd_pull
    echo ""
    if [ "${PUSH:-1}" = "1" ]; then
        cmd_push
    else
        cmd_status
    fi
}

cmd_exec() {
    local user_cmd="${1:-}"
    if [ -z "$user_cmd" ]; then
        echo "Usage: make exec CMD=\"<shell command>\"" >&2
        exit 1
    fi
    while IFS= read -r sm; do
        [ -n "$sm" ] || continue
        echo -e "${C_CYAN}${C_BOLD}==> ${sm}${C_RESET}"
        (cd "$sm" && bash -c "$user_cmd")
    done < <(submodules_list)
}

ACTION="${1:-status}"
shift || true
case "$ACTION" in
    init)   cmd_init "$@" ;;
    status) cmd_status "$@" ;;
    pull)   cmd_pull "$@" ;;
    push)   cmd_push "$@" ;;
    sync)   cmd_sync "$@" ;;
    exec)   cmd_exec "$*" ;;
    *)
        echo "Unknown action: $ACTION (use: init | status | pull | push | sync | exec)" >&2
        exit 1
        ;;
esac
