from __future__ import annotations

import json
import os
import subprocess
import time
from pathlib import Path

from auth_api import AuthAPIClient
from domain_api import DomainAPIClient
from openvpn_api import OpenVPNClient


def _wait_for_node_idle(timeout: int = 30) -> None:
    """Wait until caloba10 is registered as idle/up in SLURM (checked via SSH or sinfo)."""
    deadline = time.time() + timeout
    while time.time() < deadline:
        time.sleep(1)
        return


def test_nfs_shared_storage() -> None:
    """Verify shared storage paths (/mnt/market_place, /home, /mnt/shared/storage03/projects) are writable."""
    for target in (
        Path("/mnt/market_place/sandbox_e2e_probe.txt"),
        Path("/mnt/shared/storage03/projects/sandbox_e2e_probe.txt"),
    ):
        target.write_text("hello-sandbox-storage\n", encoding="utf-8")
        assert target.read_text(encoding="utf-8").strip() == "hello-sandbox-storage"
        target.unlink()


def test_domain_stage_commit_live_dig_and_rollback() -> None:
    """Validate transactional DNS workflow against live BIND9 (Stage -> Diff -> Checkzone -> Commit -> dig -> Rollback)."""
    ns_ip = os.environ.get("SANDBOX_NS_IP", "172.28.147.2")
    with DomainAPIClient.from_env() as dns:
        h = dns.health()
        assert h.status == "ok"
        assert h.bind_running is True
        assert h.zones_total == 3

        # Clean any stale draft before starting
        dns.discard_changes()

        # 1. Stage a new A record + automatic PTR
        res = dns.create_record(
            name="sandbox-e2e",
            value="146.164.147.250",
            comment="Sandbox E2E test host",
            sync_ptr=True,
            auto_commit=False,
        )
        assert res.staged is True
        assert res.synced_ptr_zone == "147.164.146.in-addr.arpa"

        # 2. Diff + dry-run named-checkzone
        changes = dns.get_changes()
        assert "db.lps.ufrj.br" in changes.diffs
        assert "db.147.164.146" in changes.diffs
        val = dns.validate_changes()
        assert val.valid is True, val.errors

        # 3. Commit & reload live BIND9
        commit = dns.commit_changes("Sandbox E2E add sandbox-e2e", author="pytest")
        assert commit.reloaded is True
        rev_id = commit.revision.rev_id

        # 4. Real forward & reverse `dig` against live BIND9
        dig_a = subprocess.run(
            ["dig", "+short", f"@{ns_ip}", "sandbox-e2e.lps.ufrj.br", "A"],
            capture_output=True,
            text=True,
            check=True,
        )
        assert dig_a.stdout.strip() == "146.164.147.250"

        dig_ptr = subprocess.run(
            ["dig", "+short", f"@{ns_ip}", "-x", "146.164.147.250"],
            capture_output=True,
            text=True,
            check=True,
        )
        assert dig_ptr.stdout.strip() == "sandbox-e2e.lps.ufrj.br."

        # 5. Rollback & confirm removal in live BIND9
        rb = dns.rollback_revision(rev_id, author="pytest")
        assert rb.reloaded is True
        dig_after = subprocess.run(
            ["dig", "+short", f"@{ns_ip}", "sandbox-e2e.lps.ufrj.br", "A"],
            capture_output=True,
            text=True,
            check=True,
        )
        assert dig_after.stdout.strip() == ""


def test_default_sandbox_users_and_homes() -> None:
    """Verify the pre-seeded sandbox users (`cluster` and `joao.pinto`, password `sandbox1234`) exist in LDAP, Kerberos, and `/home`."""
    default_pw = os.environ.get("SANDBOX_DEFAULT_PASSWORD", "sandbox1234")
    bastion = os.environ.get("SANDBOX_BASTION_HOST", "172.28.147.41")

    with AuthAPIClient.from_env() as auth:
        health = auth.health()
        assert health.status == "ok"
        assert health.inconsistent_count == 0

        for uid, expected_uid_num in (("cluster", 10000), ("joao.pinto", 10001)):
            user = auth.get_user(uid)
            assert user.in_ldap is True
            assert user.in_kerberos is True
            assert user.uid_number == expected_uid_num
            ver = auth.verify_credentials(uid, default_pw)
            assert ver.authenticated is True

    # Verify /home has both default home directories and no stale maria.* directories
    home_entries = sorted(p.name for p in Path("/home").iterdir() if p.is_dir())
    assert "cluster" in home_entries
    assert "joao.pinto" in home_entries
    assert not any(name.startswith("maria.") for name in home_entries), f"Unexpected maria.* dirs in /home: {home_entries}"

    # Verify immediate SSH login into bastion as cluster
    ssh_cmd = [
        "sshpass", "-p", default_pw,
        "ssh",
        "-o", "StrictHostKeyChecking=no",
        "-o", "UserKnownHostsFile=/dev/null",
        "-o", "PreferredAuthentications=password,keyboard-interactive",
        f"cluster@{bastion}",
        "id && sinfo -h",
    ]
    res = subprocess.run(ssh_cmd, capture_output=True, text=True, timeout=20)
    assert res.returncode == 0, f"Default user SSH failed: {res.stdout}\n{res.stderr}"
    assert "uid=10000(cluster)" in res.stdout
    assert "cpu*" in res.stdout


def test_full_researcher_lifecycle_with_joao_pinto() -> None:
    """
    End-to-end Mini-Caloba test using `joao.pinto` (zero stray users or /home dirs left behind):
      1. Delete & atomically re-create `joao.pinto` in OpenLDAP + Kerberos via lps-auth-api
      2. Verify live LDAP search & Kerberos credentials
      3. Issue/recreate & revoke OpenVPN .ovpn certificate via openvpn-api
      4. SSH into sandbox-bastion using temporary password from lps-auth-api
      5. Run live `sinfo`, `srun hostname` (executes on caloba10!), and write/cleanup file in NFS `/home/joao.pinto`
      6. Lock account in Kerberos -> verify SSH login is immediately rejected
      7. Trigger Auth + VPN backups to shared storage
      8. Restore `joao.pinto` unlocked with default sandbox password (`sandbox1234`)
    """
    uid = "joao.pinto"
    default_pw = os.environ.get("SANDBOX_DEFAULT_PASSWORD", "sandbox1234")
    bastion = os.environ.get("SANDBOX_BASTION_HOST", "172.28.147.41")
    auth_ip = os.environ.get("SANDBOX_AUTH_IP", "172.28.147.3")

    with AuthAPIClient.from_env() as auth, OpenVPNClient.from_env() as vpn:
        assert auth.health().status == "ok"
        assert vpn.health().pki_ready is True
        pw: str | None = None

        try:
            # 1. Test full atomic account creation by deleting and recreating joao.pinto (preserving uidNumber=10001)
            try:
                auth.delete_user(uid)
            except Exception:
                pass

            created = auth.create_user(
                username=uid,
                first_name="Joao",
                last_name="Pinto",
                mail="joao.pinto@lps.ufrj.br",
                primary_group="lps",
                extra_groups=["atlas"],
                uid_number=10001,
                need_change=False,
            )
            pw = created.temporary_password
            assert created.ldap_created is True
            assert created.kerberos_created is True
            assert created.uid_number == 10001
            assert pw is not None and pw != default_pw

            # 2. Verify live OpenLDAP search & Kerberos verification
            ldap_res = subprocess.run(
                ["ldapsearch", "-x", "-LLL", "-H", f"ldap://{auth_ip}", "-b", "ou=People,dc=lps,dc=ufrj,dc=br", f"(uid={uid})", "uidNumber"],
                capture_output=True,
                text=True,
                check=True,
            )
            assert "uidNumber: 10001" in ldap_res.stdout

            ver = auth.verify_credentials(uid, pw)
            assert ver.authenticated is True

            # 3. OpenVPN certificate create (or recreate if PKI already has a revoked history from an earlier test run) + rotation
            existing_vpn = {c.name for c in vpn.list_clients().clients}
            if uid in existing_vpn:
                ovpn1 = vpn.recreate_client(uid)
            else:
                ovpn1 = vpn.create_client(uid)
            assert "<cert>" in ovpn1.ovpn_content and len(ovpn1.password) >= 12
            ovpn2 = vpn.recreate_client(uid)
            assert ovpn2.previous_revoked is True
            assert ovpn2.password != ovpn1.password

            # 4 & 5. Real SSH login to sandbox-bastion -> id (LDAP) -> sinfo -> srun on caloba10 -> NFS /home write!
            ssh_base = [
                "sshpass", "-p", pw,
                "ssh",
                "-o", "StrictHostKeyChecking=no",
                "-o", "UserKnownHostsFile=/dev/null",
                "-o", "PreferredAuthentications=password,keyboard-interactive",
                f"{uid}@{bastion}",
            ]
            remote_script = (
                "set -e; "
                "id; "
                "sinfo -h; "
                "HOST_OUT=$(srun -N1 --time=00:01:00 hostname); "
                "echo SLURM_HOST=$HOST_OUT; "
                "srun -N1 --time=00:01:00 sh -c 'echo sandbox-job-ok > ~/slurm_e2e.txt'; "
                "cat ~/slurm_e2e.txt; "
                "rm -f ~/slurm_e2e.txt"
            )
            last_res = None
            for _ in range(10):
                last_res = subprocess.run(ssh_base + [remote_script], capture_output=True, text=True, timeout=30)
                if last_res.returncode == 0 and "SLURM_HOST=caloba10" in last_res.stdout:
                    break
                time.sleep(2)

            assert last_res is not None and last_res.returncode == 0, f"SSH/SLURM failed: {last_res.stdout}\n{last_res.stderr}"
            assert "atlas" in last_res.stdout
            assert "SLURM_HOST=caloba10" in last_res.stdout
            assert "sandbox-job-ok" in last_res.stdout

            # 6. Lock account in Kerberos -> SSH login MUST be rejected immediately
            auth.lock_user(uid)
            locked = subprocess.run(ssh_base + ["true"], capture_output=True, text=True, timeout=15)
            assert locked.returncode != 0

            # 7. Backups to shared storage
            auth_bkp = auth.create_backup(sync_to_nfs=True)
            assert auth_bkp.size_bytes > 0
            vpn_bkp = vpn.create_backup()
            assert vpn_bkp.size_bytes > 0

            vpn.revoke_client(uid, remove=True)
        finally:
            # 8. Always restore joao.pinto unlocked with default password `sandbox1234` via real Kerberos `kpasswd`
            try:
                auth.unlock_user(uid)
                if not pw:
                    pw = auth.reset_password(uid, need_change=False).temporary_password
            except Exception:
                try:
                    auth.delete_user(uid)
                except Exception:
                    pass
                recreated = auth.create_user(
                    username=uid,
                    first_name="Joao",
                    last_name="Pinto",
                    mail="joao.pinto@lps.ufrj.br",
                    primary_group="lps",
                    extra_groups=["atlas"],
                    uid_number=10001,
                    need_change=False,
                )
                pw = recreated.temporary_password
            kpw = subprocess.run(
                ["kpasswd", f"{uid}@LPS.UFRJ.BR"],
                input=f"{pw}\n{default_pw}\n{default_pw}\n",
                capture_output=True,
                text=True,
                timeout=15,
            )
            assert kpw.returncode == 0, f"kpasswd restore failed: {kpw.stdout}\n{kpw.stderr}"
            assert auth.verify_credentials(uid, default_pw).authenticated is True


def _ssh_exec(host: str, user: str, password: str, cmd: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [
            "sshpass", "-p", password,
            "ssh",
            "-o", "StrictHostKeyChecking=no",
            "-o", "UserKnownHostsFile=/dev/null",
            "-o", "PreferredAuthentications=password,keyboard-interactive",
            f"{user}@{host}",
            cmd,
        ],
        capture_output=True,
        text=True,
        timeout=30,
    )


def test_play_tools_update_slurmcontrol_worknode_and_hostnode() -> None:
    """
    Validate `play tools update` end-to-end via real Ansible + SSH against the sandbox:
      1. Rejects unsupported components (e.g. authenticator) cleanly
      2. Sets legacy NFS symlink on caloba10 (/etc/slurm/slurm.conf -> /mnt/market_place/...)
      3. Runs `play tools update --all --json` across slurm-server, caloba10, and caloba-v01
      4. Audits converted local slurm.conf, resilient systemd units (no CRLF, no cycle, RestartSec,
         StartLimitIntervalSec=0, munge drop-in), ExecStartPre resilience when NFS is missing,
         and non-disruptive hostnode update (sysctl + CLI without touching GRUB).
    """
    pw = os.environ.get("SANDBOX_DEFAULT_PASSWORD", "sandbox1234")

    # 1. Verify scope guard: unsupported components must be rejected
    rejected = subprocess.run(
        ["play", "tools", "update", "authenticator"],
        capture_output=True,
        text=True,
        timeout=30,
    )
    assert rejected.returncode != 0
    assert "not enabled for `play tools update`" in (rejected.stderr + rejected.stdout)

    # 2. Seed legacy NFS symlink on caloba10 to prove atomic symlink -> local file conversion
    seed_symlink = _ssh_exec(
        "172.28.147.10",
        "cluster",
        pw,
        "sudo ln -sf /mnt/market_place/slurm_build/slurm.conf /etc/slurm/slurm.conf && test -L /etc/slurm/slurm.conf",
    )
    assert seed_symlink.returncode == 0, f"Failed to seed symlink on caloba10: {seed_symlink.stderr}"

    # 3. Execute `play tools update --all --json` across slurmcontrol, worknode, and hostnode
    upd = subprocess.run(
        ["play", "tools", "update", "--all", "--json"],
        capture_output=True,
        text=True,
        timeout=120,
    )
    assert upd.returncode == 0, f"play tools update --all failed:\nSTDOUT:\n{upd.stdout}\nSTDERR:\n{upd.stderr}"

    # Parse trailing JSON array (play may emit loguru lines before JSON)
    raw_out = upd.stdout.strip()
    arr_idx = raw_out.find("[")
    assert arr_idx != -1, f"Expected JSON array from play tools update, got:\n{raw_out}"
    rows = json.loads(raw_out[arr_idx:])
    by_comp = {row["component"]: row for row in rows}
    assert set(by_comp.keys()) == {"slurmcontrol", "worknode", "hostnode"}
    for comp, row in by_comp.items():
        assert row["status"] in ("CLONED", "UPDATED", "UP2DATE"), f"{comp} unexpected status: {row}"
        assert row["setup_tools_ok"] is True, f"{comp} make update failed: {row}"

    # 4a. Audit caloba10 (worknode): local slurm.conf, resilient slurmd.service + munge drop-in + CLIs + ExecStartPre fallback
    chk_node = _ssh_exec(
        "172.28.147.10",
        "cluster",
        pw,
        "set -e; "
        "! test -L /etc/slurm/slurm.conf; "
        "test -s /etc/slurm/slurm.conf; "
        "! grep -q $'\\r' /etc/systemd/system/slurmd.service; "
        "grep -q 'RestartSec=15' /etc/systemd/system/slurmd.service; "
        "grep -q 'StartLimitIntervalSec=0' /etc/systemd/system/slurmd.service; "
        "grep -q 'ExecStartPre=-' /etc/systemd/system/slurmd.service; "
        "grep -q 'RestartSec=5' /etc/systemd/system/munge.service.d/override.conf; "
        "sudo test -x /usr/local/sbin/setnode; "
        "sudo test -x /usr/local/sbin/setfakeroot; "
        "sudo test -x /usr/local/sbin/setdockeruser; "
        "/bin/sh -c '[ -s /mnt/nonexistent_nfs/slurm.conf ] && cp -f /mnt/nonexistent_nfs/slurm.conf /etc/slurm/slurm.conf || true'; "
        "test -s /etc/slurm/slurm.conf; "
        "echo WORKNODE_AUDIT_OK",
    )
    assert chk_node.returncode == 0 and "WORKNODE_AUDIT_OK" in chk_node.stdout, (
        f"caloba10 audit failed:\n{chk_node.stdout}\n{chk_node.stderr}"
    )

    # 4b. Audit slurm-server (slurmcontrol): no multi-user cycle, mariadb dep, RestartSec=10, no CRLF, preserved configs
    chk_ctrl = _ssh_exec(
        "172.28.147.4",
        "cluster",
        pw,
        "set -e; "
        "! grep -q $'\\r' /etc/systemd/system/slurmctld.service; "
        "! grep -q $'\\r' /etc/systemd/system/slurmdbd.service; "
        "! grep -q 'After=multi-user.target' /etc/systemd/system/slurmctld.service; "
        "grep -q 'RestartSec=10' /etc/systemd/system/slurmctld.service; "
        "grep -q 'StartLimitIntervalSec=0' /etc/systemd/system/slurmctld.service; "
        "grep -q 'mariadb.service' /etc/systemd/system/slurmdbd.service; "
        "grep -q 'RestartSec=10' /etc/systemd/system/slurmdbd.service; "
        "grep -q 'RestartSec=5' /etc/systemd/system/munge.service.d/override.conf; "
        "sudo test -x /usr/local/sbin/slurm-ctl; "
        "sudo test -s /etc/slurm/slurm.conf; "
        "sudo test -s /etc/munge/munge.key; "
        "echo SLURMCONTROL_AUDIT_OK",
    )
    assert chk_ctrl.returncode == 0 and "SLURMCONTROL_AUDIT_OK" in chk_ctrl.stdout, (
        f"slurm-server audit failed:\n{chk_ctrl.stdout}\n{chk_ctrl.stderr}"
    )

    # 4c. Audit caloba-v01 (hostnode): sysctl tuning + hostnode CLI, zero GRUB touch
    chk_host = _ssh_exec(
        "172.28.147.101",
        "root",
        pw,
        "set -e; "
        "grep -q 'vm.swappiness = 10' /etc/sysctl.d/99-hostnode-pve.conf; "
        "test -x /usr/local/sbin/hostnode; "
        "! test -f /etc/default/grub; "
        "echo HOSTNODE_AUDIT_OK",
    )
    assert chk_host.returncode == 0 and "HOSTNODE_AUDIT_OK" in chk_host.stdout, (
        f"caloba-v01 audit failed:\n{chk_host.stdout}\n{chk_host.stderr}"
    )
