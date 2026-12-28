FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        bind9 \
        bind9utils \
        dnsutils \
        procps \
        python3 \
        python3-pip \
        python3-venv && \
    rm -rf /var/lib/apt/lists/*

# Keep Debian 13 BIND 9.20's stock /etc/bind/named.conf; deploy zones & options cleanly
COPY services/domain/files/bind/named.conf.local /etc/bind/named.conf.local
COPY sandbox/config/named.conf.options /etc/bind/named.conf.options

# Install lps-domain-api server + CLI into isolated venv
WORKDIR /opt/lps-domain-api
COPY services/domain/server/requirements.txt ./requirements.txt
RUN python3 -m venv /opt/lps-domain-api/.venv && \
    /opt/lps-domain-api/.venv/bin/pip install --no-cache-dir --only-binary=:all: -r requirements.txt

COPY services/domain/server/app ./app
COPY services/domain/api /tmp/domain-api
RUN /opt/lps-domain-api/.venv/bin/pip install --no-cache-dir /tmp/domain-api && \
    rm -rf /tmp/domain-api && \
    ln -sf /opt/lps-domain-api/.venv/bin/domain-dns /usr/local/sbin/domain-dns

COPY sandbox/images/domain/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 53/udp 53/tcp 8082/tcp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
