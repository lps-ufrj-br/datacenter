FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        openssh-server \
        sudo \
        git \
        make \
        python3 \
        procps && \
    rm -rf /var/lib/apt/lists/*

# Proxmox VE physical hostnodes authenticate as root over SSH
RUN mkdir -p /etc/ssh/sshd_config.d /run/sshd && \
    printf "PermitRootLogin yes\nPasswordAuthentication yes\n" > /etc/ssh/sshd_config.d/60-sandbox.conf

COPY sandbox/images/common/prepare_local_repo.sh /usr/local/bin/prepare_local_repo.sh
COPY sandbox/images/hostnode/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/prepare_local_repo.sh /usr/local/bin/entrypoint.sh

EXPOSE 22/tcp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
