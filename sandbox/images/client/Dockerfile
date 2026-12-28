FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        jq \
        git \
        dnsutils \
        ldap-utils \
        krb5-user \
        openssh-client \
        sshpass \
        nfs-common \
        python3 \
        python3-pip \
        python3-venv && \
    rm -rf /var/lib/apt/lists/*

# Install all 3 official LPS service SDKs & CLIs + datacenter_api (`play`) + pytest in one clean venv
COPY services/domain/api /opt/sdks/domain-api
COPY services/authenticator/api /opt/sdks/auth-api
COPY services/openvpn/api /opt/sdks/openvpn-api
COPY apps/datacenter_api /opt/sdks/datacenter-api

RUN python3 -m venv /opt/sandbox-venv && \
    /opt/sandbox-venv/bin/pip install --no-cache-dir pytest \
        /opt/sdks/domain-api \
        /opt/sdks/auth-api \
        /opt/sdks/openvpn-api \
        /opt/sdks/datacenter-api && \
    ln -sf /opt/sandbox-venv/bin/domain-dns /usr/local/bin/domain-dns && \
    ln -sf /opt/sandbox-venv/bin/auth-user /usr/local/bin/auth-user && \
    ln -sf /opt/sandbox-venv/bin/auth-backup /usr/local/bin/auth-backup && \
    ln -sf /opt/sandbox-venv/bin/vpn-user /usr/local/bin/vpn-user && \
    ln -sf /opt/sandbox-venv/bin/vpn-backup /usr/local/bin/vpn-backup && \
    ln -sf /opt/sandbox-venv/bin/play /usr/local/bin/play && \
    ln -sf /opt/sandbox-venv/bin/ansible-playbook /usr/local/bin/ansible-playbook && \
    ln -sf /opt/sandbox-venv/bin/pytest /usr/local/bin/pytest

ENV PATH="/opt/sandbox-venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

COPY sandbox/images/common/mount_nfs.sh /usr/local/bin/mount_nfs.sh
COPY sandbox/images/client/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/mount_nfs.sh /usr/local/bin/entrypoint.sh

WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
