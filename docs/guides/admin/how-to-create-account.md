# How to Create a New User Account

This guide explains how to provision a new user account on the **LPS / Caloba Cluster** across **OpenLDAP** and **MIT Kerberos** (`LPS.UFRJ.BR`), and optionally issue an **OpenVPN** profile.

> **Important:** All usernames MUST follow the lowercase `first.lastname` convention (e.g., `maria.silva`, `joao.pinto`).

---

## 1. Recommended Method — Atomic CLI (`auth-user` via `lps-auth-api`)

On `auth-server.lps.ufrj.br` (`146.164.147.3`), `auth-user` talks to `lps-auth-api` (`:8081`) and atomically creates both the OpenLDAP `posixAccount` (auto-allocating `uidNumber >= 10000`) and the MIT Kerberos principal (with a random one-time temporary password and `+needchange`):

```bash
ssh cluster@auth-server.lps.ufrj.br

# Create user in OpenLDAP + Kerberos atomically
sudo auth-user create maria.silva \
  --first-name "Maria" \
  --last-name "Silva" \
  --mail maria.silva@lps.ufrj.br \
  --group lps \
  --extra-group atlas
```

**Common Day-2 Commands (`auth-user`):**
```bash
sudo auth-user list                         # Unified LDAP + Kerberos inventory
sudo auth-user list --only-inconsistent     # Detect LDAP/Kerberos drift
sudo auth-user reset-password maria.silva   # Issue new one-time temporary password
sudo auth-user lock maria.silva             # Suspend login (-allow_tix, keeps /home)
sudo auth-user unlock maria.silva           # Restore login (+allow_tix)
sudo auth-user delete maria.silva --force   # Permanent removal
```

### Optional: Issue OpenVPN Certificate (`vpn-server`)
```bash
ssh cluster@vpn-server.lps.ufrj.br
vpn-user create maria.silva -d ./ovpn-out
```

*(Alternatively, run full onboarding across LDAP + Kerberos + OpenVPN + welcome email in a single command via `play user create` in [`apps/datacenter_api`](../../../apps/datacenter_api/README.md).)*

**Note:** All new users must change their temporary Kerberos password on first login using `kpasswd`.

---

## 2. Legacy / Manual Fallback (LAM + `kadmin`)

If you ever need to perform manual break-glass steps without `auth-user`:

1. **OpenLDAP (LAM):**
   - Connect to the lab network (or VPN) and open [LDAP Account Manager](http://auth-server.lps.ufrj.br/lam/).
   - Create a new user (`first name`, `last name`, Unix tab `first.lastname`, primary group `lps`).
2. **MIT Kerberos (`kadmin.local` on `auth-server`):**
   ```bash
   ssh cluster@auth-server.lps.ufrj.br
   sudo kadmin.local -q "add_principal -policy user +needchange maria.silva"
   ```

---

See also: [`services/authenticator/README.md`](../../../services/authenticator/README.md) · [`docs/RUNBOOK.md`](../../RUNBOOK.md)
