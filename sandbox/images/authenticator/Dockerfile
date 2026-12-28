FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN apt-get update && \
    echo "slapd slapd/no_configuration boolean true" | debconf-set-selections && \
    echo "krb5-config krb5-config/default_realm string LPS.UFRJ.BR" | debconf-set-selections && \
    echo "krb5-config krb5-config/kerberos_servers string 127.0.0.1" | debconf-set-selections && \
    echo "krb5-config krb5-config/admin_server string 127.0.0.1" | debconf-set-selections && \
    apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        debconf-utils \
        nfs-common \
        procps \
        slapd \
        ldap-utils \
        krb5-kdc \
        krb5-admin-server \
        krb5-user \
        python3 \
        python3-pip \
        python3-venv && \
    rm -rf /var/lib/apt/lists/*

COPY sandbox/config/krb5.conf /etc/krb5.conf
COPY services/authenticator/files/kadm5.acl /etc/krb5kdc/kadm5.acl

# Install lps-auth-api server + CLI directly from services/authenticator
WORKDIR /opt/lps-auth-api
COPY services/authenticator/server/requirements.txt ./requirements.txt
RUN python3 -m venv /opt/lps-auth-api/.venv && \
    /opt/lps-auth-api/.venv/bin/pip install --no-cache-dir --only-binary=:all: -r requirements.txt

COPY services/authenticator/server/app ./app
COPY services/authenticator/api /tmp/auth-api
RUN /opt/lps-auth-api/.venv/bin/pip install --no-cache-dir /tmp/auth-api && \
    rm -rf /tmp/auth-api && \
    ln -sf /opt/lps-auth-api/.venv/bin/auth-user /usr/local/sbin/auth-user && \
    ln -sf /opt/lps-auth-api/.venv/bin/auth-backup /usr/local/sbin/auth-backup

COPY sandbox/images/common/mount_nfs.sh /usr/local/bin/mount_nfs.sh
COPY sandbox/images/authenticator/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/mount_nfs.sh /usr/local/bin/entrypoint.sh

EXPOSE 389/tcp 88/tcp 88/udp 8081/tcp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
