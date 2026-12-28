FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    echo "libnss-ldapd libnss-ldapd/nsswitch multiselect passwd, group, shadow" | debconf-set-selections && \
    echo "nslcd nslcd/ldap-uris string ldap://172.28.147.3/" | debconf-set-selections && \
    echo "nslcd nslcd/ldap-base string dc=lps,dc=ufrj,dc=br" | debconf-set-selections && \
    apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        debconf-utils \
        nfs-common \
        procps \
        openssh-server \
        sudo \
        git \
        make \
        python3 \
        munge \
        libmunge2 \
        slurmd \
        slurm-client \
        nslcd \
        libnss-ldapd \
        libpam-krb5 \
        krb5-user && \
    rm -rf /var/lib/apt/lists/*

RUN id slurm >/dev/null 2>&1 || useradd -r -s /bin/false slurm

# SSHD + passwordless sudo for cluster admin (mirrors production worknodes)
RUN mkdir -p /etc/ssh/sshd_config.d /etc/sudoers.d && \
    printf "UsePAM yes\nPasswordAuthentication yes\nKbdInteractiveAuthentication yes\nPermitRootLogin no\nGSSAPIAuthentication yes\n" \
    > /etc/ssh/sshd_config.d/60-sandbox.conf && \
    printf "cluster ALL=(ALL) NOPASSWD: ALL\n" > /etc/sudoers.d/cluster && \
    chmod 0440 /etc/sudoers.d/cluster

COPY sandbox/images/common/mount_nfs.sh /usr/local/bin/mount_nfs.sh
COPY sandbox/images/common/install_slurm_from_build.sh /usr/local/bin/install_slurm_from_build.sh
COPY sandbox/images/common/prepare_local_repo.sh /usr/local/bin/prepare_local_repo.sh
COPY sandbox/images/node/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/mount_nfs.sh /usr/local/bin/install_slurm_from_build.sh /usr/local/bin/prepare_local_repo.sh /usr/local/bin/entrypoint.sh

EXPOSE 6818/tcp 22/tcp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
