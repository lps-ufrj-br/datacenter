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
        openssh-client \
        munge \
        libmunge2 \
        slurm-client \
        nslcd \
        libnss-ldapd \
        libpam-krb5 \
        krb5-user \
        libpam-google-authenticator && \
    rm -rf /var/lib/apt/lists/*

# Enable pam_mkhomedir so first SSH login automatically creates /home/<user> on shared NFS
RUN grep -q "pam_mkhomedir.so" /etc/pam.d/common-session || \
    echo "session optional pam_mkhomedir.so skel=/etc/skel umask=0022" >> /etc/pam.d/common-session

# SSHD configuration for Kerberos/LDAP PAM login
RUN mkdir -p /etc/ssh/sshd_config.d && \
    printf "UsePAM yes\nPasswordAuthentication yes\nKbdInteractiveAuthentication yes\nPermitRootLogin no\nGSSAPIAuthentication yes\n" \
    > /etc/ssh/sshd_config.d/60-sandbox.conf

COPY sandbox/images/common/mount_nfs.sh /usr/local/bin/mount_nfs.sh
COPY sandbox/images/common/install_slurm_from_build.sh /usr/local/bin/install_slurm_from_build.sh
COPY sandbox/images/bastion/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/mount_nfs.sh /usr/local/bin/install_slurm_from_build.sh /usr/local/bin/entrypoint.sh

EXPOSE 22/tcp

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
