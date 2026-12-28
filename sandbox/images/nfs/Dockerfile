FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        bash \
        dbus \
        rpcbind \
        nfs-ganesha \
        nfs-ganesha-vfs \
        procps && \
    rm -rf /var/lib/apt/lists/*

COPY config/ganesha.conf /etc/ganesha/ganesha.conf
COPY images/nfs/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 2049/tcp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
