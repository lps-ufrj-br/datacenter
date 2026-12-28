FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        build-essential \
        gcc \
        make \
        dpkg-dev \
        libmunge-dev \
        libdbus-1-dev \
        libssl-dev \
        libpam0g-dev \
        libmariadb-dev-compat \
        libmariadb-dev \
        libhttp-parser-dev \
        libjson-c-dev \
        bzip2 \
        wget \
        curl \
        ruby \
        ruby-dev \
        rubygems && \
    gem install --no-document fpm && \
    rm -rf /var/lib/apt/lists/*

COPY images/slurm-builder/build.sh /usr/local/bin/build.sh
RUN chmod +x /usr/local/bin/build.sh

ENTRYPOINT ["/usr/local/bin/build.sh"]
