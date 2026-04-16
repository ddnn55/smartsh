FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    bash \
    ca-certificates \
    curl \
    fish \
    git \
    procps \
    zsh \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /workspace

COPY . /workspace

RUN chmod +x /workspace/install.sh /workspace/bin/smartsh /workspace/test/container-entrypoint.sh

ENTRYPOINT ["/workspace/test/container-entrypoint.sh"]
