# Dev environment for a Rails app built from rodjenkins/rails-app-template:
# Ruby, the PostgreSQL 18 client, Chromium for Capybara, Terraform, AWS CLI,
# gitleaks and Claude Code. Builds on arm64 (Apple Silicon) and amd64.
# No Node: tailwindcss-rails ships the standalone Tailwind binary.

FROM ruby:4.0.10-slim-trixie

ARG TERRAFORM_VERSION=1.16.5
ARG AWSCLI_VERSION=2.37.13
ARG AWSCLI_PGP_FINGERPRINT=FB5DB77FD5C118B80511ADA8A6310ACC4672475C
ARG GITLEAKS_VERSION=8.30.1
ARG GITLEAKS_SHA256_AMD64=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
ARG GITLEAKS_SHA256_ARM64=e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080
ARG CLAUDE_CODE_VERSION=2.1.299

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Base packages, Rails build dependencies and Chromium for Capybara.
# procps gives start-dev.sh pgrep.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash-completion build-essential ca-certificates chromium curl git gpg jq less \
      libpq-dev libyaml-dev make openssh-client procps sudo unzip vim-tiny \
 && rm -rf /var/lib/apt/lists/*

# PostgreSQL 18 client from PGDG.
RUN install -d /usr/share/postgresql-common/pgdg \
 && curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc \
      | gpg --dearmor -o /usr/share/postgresql-common/pgdg/apt.postgresql.org.gpg \
 && . /etc/os-release \
 && echo "deb [signed-by=/usr/share/postgresql-common/pgdg/apt.postgresql.org.gpg] https://apt.postgresql.org/pub/repos/apt ${VERSION_CODENAME}-pgdg main" \
      > /etc/apt/sources.list.d/pgdg.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends postgresql-client-18 \
 && rm -rf /var/lib/apt/lists/*
# BEGIN docker-outside-of-docker

# Docker CLI and buildx only, from Docker's signed apt repository, so Kamal
# can build with the host's Docker (socket mounted in docker-compose.yml).
# No daemon: docker-ce, containerd and dockerd are not installed. The build
# fails unless the key is Docker's published release key.
RUN install -d -m 0755 /etc/apt/keyrings \
 && curl -fsSL https://download.docker.com/linux/debian/gpg \
      | gpg --dearmor -o /etc/apt/keyrings/docker.gpg \
 && gpg --show-keys --with-colons /etc/apt/keyrings/docker.gpg \
      | awk -F: '$1 == "fpr" { print $10 }' \
      | grep -x 9DC858229FC7DD38854AE2D88D81803C0EBFCD88 >/dev/null \
 && . /etc/os-release \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian ${VERSION_CODENAME} stable" \
      > /etc/apt/sources.list.d/docker.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends docker-ce-cli docker-buildx-plugin \
 && rm -rf /var/lib/apt/lists/*
# END docker-outside-of-docker

# Non-root user with passwordless sudo.
RUN useradd -ms /bin/bash dev \
 && echo "dev ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/dev \
 && chmod 0440 /etc/sudoers.d/dev

# The host's ~/.ssh is mounted read-only, so SSH can't add new host keys
# there. Write them to a container-local file first in the list, and
# still trust everything already in the host's known_hosts.
RUN install -d -m 0700 -o dev -g dev /home/dev/.ssh-local \
 && printf '%s\n' \
      'Host *' \
      '    UserKnownHostsFile ~/.ssh-local/known_hosts ~/.ssh/known_hosts' \
      > /etc/ssh/ssh_config.d/10-devcontainer-known-hosts.conf

WORKDIR /tmp/build

# Terraform: checked against HashiCorp's published SHA256SUMS.
RUN arch="$(dpkg --print-architecture)" \
 && zip="terraform_${TERRAFORM_VERSION}_linux_${arch}.zip" \
 && curl -fsSLO "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/${zip}" \
 && curl -fsSLO "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_SHA256SUMS" \
 && grep " ${zip}\$" "terraform_${TERRAFORM_VERSION}_SHA256SUMS" | sha256sum -c - \
 && unzip -q "${zip}" terraform -d /usr/local/bin \
 && rm -rf /tmp/build/*

# AWS CLI v2, pinned version, arch picked automatically (aarch64 / x86_64).
# Checked against AWS's PGP signature with the AWS CLI Team key committed
# next to this file (from the AWS CLI install guide). The build fails unless
# that exact key signed the zip, so a swapped key file fails too.
COPY awscli-public-key.asc /tmp/build/awscli-public-key.asc
RUN url="https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m)-${AWSCLI_VERSION}.zip" \
 && curl -fsSL -o awscliv2.zip "${url}" \
 && curl -fsSL -o awscliv2.zip.sig "${url}.sig" \
 && GNUPGHOME="$(mktemp -d)" \
 && export GNUPGHOME \
 && gpg --batch --quiet --import awscli-public-key.asc \
 && gpg --batch --status-fd 1 --verify awscliv2.zip.sig awscliv2.zip \
      | grep "^\[GNUPG:\] VALIDSIG ${AWSCLI_PGP_FINGERPRINT} " >/dev/null \
 && rm -rf "${GNUPGHOME}" \
 && unzip -q awscliv2.zip \
 && ./aws/install \
 && rm -rf /tmp/build/*

# gitleaks: sha256-verified per arch.
RUN arch="$(dpkg --print-architecture)" \
 && if [ "$arch" = "arm64" ]; then gl_arch=arm64; gl_sha="$GITLEAKS_SHA256_ARM64"; \
    else gl_arch=x64; gl_sha="$GITLEAKS_SHA256_AMD64"; fi \
 && curl -fsSL -o gitleaks.tgz "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${gl_arch}.tar.gz" \
 && echo "${gl_sha}  gitleaks.tgz" | sha256sum -c - \
 && tar xzf gitleaks.tgz -C /usr/local/bin gitleaks \
 && rm -rf /tmp/build/*

# Locale. The slim image ships no locales; C.UTF-8 is built into glibc.
ENV LANG=C.UTF-8 LC_ALL=C.UTF-8
RUN printf '%s\n' 'export LANG=C.UTF-8' 'export LC_ALL=C.UTF-8' > /etc/profile.d/locale.sh

USER dev
WORKDIR /home/dev

# Claude Code CLI (native installer, pinned version) into ~/.local/bin.
RUN curl -fsSL https://claude.ai/install.sh | bash -s "${CLAUDE_CODE_VERSION}" \
 && mkdir -p /home/dev/.claude /home/dev/.aws \
 && printf '%s\n' \
      'export PATH="$HOME/.local/bin:$PATH"' \
      'complete -C /usr/local/bin/aws_completer aws' \
      'complete -C /usr/local/bin/terraform terraform' \
      >> /home/dev/.bashrc
ENV PATH="/home/dev/.local/bin:${PATH}"

WORKDIR /workspace
