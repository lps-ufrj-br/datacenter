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
        munge \
        libmunge2 \
        slurmctld \
        slurm-client \
        nslcd \
        libnss-ldapd \
        libpam-krb5 \
        krb5-user \
        python3 \
        python3-typer \
        python3-rich && \
    rm -rf /var/lib/apt/lists/*

# Ensure slurm system user exists
RUN id slurm >/dev/null 2>&1 || useradd -r -s /bin/false slurm

# SSHD + passwordless sudo for cluster admin (mirrors production slurm-server)
RUN mkdir -p /etc/ssh/sshd_config.d /etc/sudoers.d && \
    printf "UsePAM yes\nPasswordAuthentication yes\nKbdInteractiveAuthentication yes\nPermitRootLogin no\nGSSAPIAuthentication yes\n" \
    > /etc/ssh/sshd_config.d/60-sandbox.conf && \
    printf "cluster ALL=(ALL) NOPASSWD: ALL\n" > /etc/sudoers.d/cluster && \
    chmod 0440 /etc/sudoers.d/cluster

# Copy slurm-ctl CLI from services/slurmcontrol (zero modifications to submodule)
COPY services/slurmcontrol/files/tools/slurm-ctl /usr/local/sbin/slurm-ctl
RUN chmod 0755 /usr/local/sbin/slurm-ctl

COPY sandbox/images/common/mount_nfs.sh /usr/local/bin/mount_nfs.sh
COPY sandbox/images/common/install_slurm_from_build.sh /usr/local/bin/install_slurm_from_build.sh
COPY sandbox/images/common/prepare_local_repo.sh /usr/local/bin/prepare_local_repo.sh
COPY sandbox/images/slurm/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/mount_nfs.sh /usr/local/bin/install_slurm_from_build.sh /usr/local/bin/prepare_local_repo.sh /usr/local/bin/entrypoint.sh

EXPOSE 6817/tcp 22/tcp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
