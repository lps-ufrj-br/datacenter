# Copy architecture-independent EasyRSA & ovpn_* scripts from kylemanna/openvpn
FROM --platform=linux/amd64 kylemanna/openvpn AS ovpn-base

FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    DEBIAN_FRONTEND=noninteractive \
    EASYRSA=/usr/share/easy-rsa \
    OPENVPN=/etc/openvpn \
    EASYRSA_PKI=/etc/openvpn/pki

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        bash \
        curl \
        openssl \
        nfs-common \
        openvpn && \
    rm -rf /var/lib/apt/lists/*

COPY --from=ovpn-base /usr/share/easy-rsa /usr/share/easy-rsa
COPY --from=ovpn-base /usr/local/bin/ /usr/local/bin/
RUN if [ ! -e /usr/local/bin/easyrsa ] && [ -f /usr/share/easy-rsa/easyrsa ]; then \
        ln -sf /usr/share/easy-rsa/easyrsa /usr/local/bin/easyrsa; \
    fi && \
    chmod +x /usr/local/bin/ovpn_* /usr/share/easy-rsa/easyrsa 2>/dev/null || true

WORKDIR /srv/openvpn-api
COPY services/openvpn/server/requirements.txt ./requirements.txt
RUN pip install --no-cache-dir --only-binary=:all: -r requirements.txt

COPY services/openvpn/server/app ./app
COPY services/openvpn/api /tmp/openvpn-api
RUN pip install --no-cache-dir /tmp/openvpn-api && rm -rf /tmp/openvpn-api

COPY sandbox/images/common/mount_nfs.sh /usr/local/bin/mount_nfs.sh
COPY sandbox/images/openvpn/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/mount_nfs.sh /usr/local/bin/entrypoint.sh

EXPOSE 8080/tcp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
