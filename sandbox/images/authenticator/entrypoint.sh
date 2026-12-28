#!/usr/bin/env bash
set -euo pipefail

LDAP_BASE_DN="${LDAP_BASE_DN:-dc=lps,dc=ufrj,dc=br}"
KERBEROS_REALM="${KERBEROS_REALM:-LPS.UFRJ.BR}"
ADMIN_PW="${SANDBOX_ADMIN_PASSWORD:-sandboxadmin}"
DEFAULT_USER_PW="${SANDBOX_DEFAULT_PASSWORD:-sandbox1234}"

/usr/local/bin/mount_nfs.sh

mkdir -p /etc/lps-auth /var/backups/lps-auth /var/log/kerberos /run/slapd /var/lib/krb5kdc /etc/krb5kdc
chown openldap:openldap /run/slapd /var/lib/ldap /etc/ldap/slapd.d 2>/dev/null || true

# 1. Initialize OpenLDAP if slapd.d is empty
if [[ ! -f /etc/ldap/slapd.d/cn=config.ldif ]]; then
    echo "🌱 Initializing sandbox OpenLDAP (${LDAP_BASE_DN})..."
    debconf-set-selections <<EOF
slapd slapd/domain string lps.ufrj.br
slapd slapd/internal/adminpw password ${ADMIN_PW}
slapd slapd/internal/adminpw_again password ${ADMIN_PW}
slapd slapd/password1 password ${ADMIN_PW}
slapd slapd/password2 password ${ADMIN_PW}
slapd slapd/organization string lps.ufrj.br
slapd slapd/purge_database boolean false
slapd slapd/move_old_database boolean true
slapd slapd/no_configuration boolean false
EOF
    dpkg-reconfigure -f noninteractive slapd
fi

# Start slapd listening on ldap:/// AND ldapi:///
if ! pgrep -x slapd >/dev/null 2>&1; then
    echo "📂 Starting OpenLDAP (slapd)..."
    slapd -u openldap -g openldap -h "ldap:/// ldapi:///"
fi

# Wait for ldapi:/// socket
for _ in $(seq 1 15); do
    if ldapsearch -Q -Y EXTERNAL -H ldapi:/// -b cn=config -s base "(objectClass=*)" dn >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

# Grant local root SASL EXTERNAL manage ACL on MDB database
if ! ldapsearch -Q -Y EXTERNAL -H ldapi:/// -b cn=config "(olcDatabase={1}mdb)" olcAccess 2>/dev/null \
    | grep -q "gidNumber=0+uidNumber=0,cn=peercred,cn=external,cn=auth"; then
    ldapmodify -Q -Y EXTERNAL -H ldapi:/// <<'LDIF' || true
dn: olcDatabase={1}mdb,cn=config
changetype: modify
add: olcAccess
olcAccess: {0}to * by dn.exact=gidNumber=0+uidNumber=0,cn=peercred,cn=external,cn=auth manage by * break
LDIF
fi

# Seed ou=People, ou=group and standard LPS POSIX groups if missing
if ! ldapsearch -Q -Y EXTERNAL -H ldapi:/// -b "ou=People,${LDAP_BASE_DN}" -s base "(objectClass=*)" dn >/dev/null 2>&1; then
    echo "🌱 Seeding ou=People, ou=group, and POSIX groups (lps, atlas, alice, lhcb)..."
    ldapadd -Q -Y EXTERNAL -H ldapi:/// <<EOF || true
dn: ou=People,${LDAP_BASE_DN}
objectClass: organizationalUnit
ou: People

dn: ou=group,${LDAP_BASE_DN}
objectClass: organizationalUnit
ou: group

dn: cn=lps,ou=group,${LDAP_BASE_DN}
objectClass: posixGroup
objectClass: top
cn: lps
gidNumber: 10000

dn: cn=atlas,ou=group,${LDAP_BASE_DN}
objectClass: posixGroup
objectClass: top
cn: atlas
gidNumber: 10001

dn: cn=alice,ou=group,${LDAP_BASE_DN}
objectClass: posixGroup
objectClass: top
cn: alice
gidNumber: 10002

dn: cn=lhcb,ou=group,${LDAP_BASE_DN}
objectClass: posixGroup
objectClass: top
cn: lhcb
gidNumber: 10003
EOF
fi

# 2. Initialize MIT Kerberos KDB if missing (persist stash alongside KDB in /var/lib/krb5kdc)
if [[ ! -f /var/lib/krb5kdc/principal ]]; then
    echo "🌱 Initializing MIT Kerberos realm ${KERBEROS_REALM}..."
    kdb5_util create -r "${KERBEROS_REALM}" -s -P "${ADMIN_PW}"
    if [[ -f /etc/krb5kdc/stash ]]; then
        cp -f /etc/krb5kdc/stash /var/lib/krb5kdc/stash
        chmod 0600 /var/lib/krb5kdc/stash
    fi
    kadmin.local -q "add_policy -minlength 8 -minclasses 2 user" || true
    kadmin.local -q "add_policy -minlength 8 -minclasses 3 admin" || true
    kadmin.local -q "add_policy -minlength 8 -minclasses 3 host" || true
elif [[ ! -f /etc/krb5kdc/stash ]]; then
    if [[ -f /var/lib/krb5kdc/stash ]]; then
        cp -f /var/lib/krb5kdc/stash /etc/krb5kdc/stash
        chmod 0600 /etc/krb5kdc/stash
    else
        kdb5_util -r "${KERBEROS_REALM}" -P "${ADMIN_PW}" stash -f /etc/krb5kdc/stash
        cp -f /etc/krb5kdc/stash /var/lib/krb5kdc/stash
        chmod 0600 /etc/krb5kdc/stash /var/lib/krb5kdc/stash
    fi
fi

if ! pgrep -x krb5kdc >/dev/null 2>&1; then
    echo "🔐 Starting MIT Kerberos KDC (krb5kdc)..."
    krb5kdc
fi

if ! pgrep -x kadmind >/dev/null 2>&1; then
    echo "🔑 Starting MIT Kerberos Admin/kpasswd daemon (kadmind)..."
    kadmind
fi

# 3. Seed default sandbox users (`cluster` and `joao.pinto`, password `sandbox1234`)
#    in OpenLDAP, MIT Kerberos, and shared /home
seed_sandbox_user() {
    local uid="$1"
    local given_name="$2"
    local sn="$3"
    local uid_num="$4"
    local extra_group="${5:-}"
    local full_cn="${given_name} ${sn}"
    local home_dir="/home/${uid}"

    if ! ldapsearch -Q -Y EXTERNAL -H ldapi:/// -b "ou=People,${LDAP_BASE_DN}" "(uid=${uid})" dn 2>/dev/null | grep -q "^dn:"; then
        echo "👤 Seeding default OpenLDAP user '${uid}' (uidNumber=${uid_num}, group=lps)..."
        ldapadd -Q -Y EXTERNAL -H ldapi:/// <<EOF
dn: cn=${full_cn},ou=People,${LDAP_BASE_DN}
objectClass: posixAccount
objectClass: inetOrgPerson
objectClass: organizationalPerson
objectClass: person
uid: ${uid}
cn: ${full_cn}
givenName: ${given_name}
sn: ${sn}
uidNumber: ${uid_num}
gidNumber: 10000
homeDirectory: ${home_dir}
loginShell: /bin/bash
mail: ${uid}@lps.ufrj.br
EOF
        ldapmodify -Q -Y EXTERNAL -H ldapi:/// <<EOF || true
dn: cn=lps,ou=group,${LDAP_BASE_DN}
changetype: modify
add: memberUid
memberUid: ${uid}
EOF
        if [[ -n "${extra_group}" ]]; then
            ldapmodify -Q -Y EXTERNAL -H ldapi:/// <<EOF || true
dn: cn=${extra_group},ou=group,${LDAP_BASE_DN}
changetype: modify
add: memberUid
memberUid: ${uid}
EOF
        fi
    fi

    if ! kadmin.local -q "getprinc ${uid}@${KERBEROS_REALM}" 2>/dev/null | grep -q "Principal: ${uid}@${KERBEROS_REALM}"; then
        echo "🔑 Seeding default Kerberos principal '${uid}@${KERBEROS_REALM}'..."
        kadmin.local -q "addprinc -pw ${DEFAULT_USER_PW} -policy user ${uid}@${KERBEROS_REALM}"
    fi

    if [[ ! -d "${home_dir}" ]]; then
        echo "📁 Creating shared home directory ${home_dir} (${uid_num}:10000)..."
        mkdir -p "${home_dir}"
        cp -a /etc/skel/. "${home_dir}/" 2>/dev/null || true
    fi
    chown -R "${uid_num}:10000" "${home_dir}" 2>/dev/null || true
    chmod 0755 "${home_dir}" 2>/dev/null || true
}

seed_sandbox_user "cluster" "Cluster" "Admin" 10000 ""
seed_sandbox_user "joao.pinto" "Joao" "Pinto" 10001 "atlas"

# Persist /etc/lps-auth/.env for local auth-user / auth-backup CLIs
cat <<EOF > /etc/lps-auth/.env
LDAP_BASE_DN=${LDAP_BASE_DN}
LDAP_LOCAL_URI=ldapi:///
KERBEROS_REALM=${KERBEROS_REALM}
AUTH_API_BIND=${AUTH_API_BIND:-0.0.0.0}
AUTH_API_PORT=${AUTH_API_PORT:-8081}
AUTH_API_URL=http://127.0.0.1:${AUTH_API_PORT:-8081}
AUTH_API_KEY=${AUTH_API_KEY:-sandbox-auth-key-2026}
AUTH_API_ENABLE_DOCS=true
AUTH_BACKUP_LOCAL_DIR=/var/backups/lps-auth
BACKUP_DIR=/mnt/market_place/data
EOF
chmod 0600 /etc/lps-auth/.env

echo "🚀 Starting lps-auth-api on 0.0.0.0:${AUTH_API_PORT:-8081}..."
cd /opt/lps-auth-api
exec /opt/lps-auth-api/.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port "${AUTH_API_PORT:-8081}"
