FROM docker.io/docker/sandbox-templates:codex-docker

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

USER root

# Devbox・Nix・キットが使用する基本コマンド
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        git \
        jq \
        procps \
        xz-utils \
        vim \
    && rm -rf /var/lib/apt/lists/*

# Devbox CLI をインストールし、agent でも実行できるよう
# /usr/local/bin/devbox の実行権限を設定する。
RUN curl -fsSL https://get.jetify.com/devbox | bash -s -- -f \
    && chmod 0755 /usr/local/bin/devbox

# agent が Nix をシングルユーザーモードでインストールできるよう、/nix を agent 所有で作成する。
RUN install -d -o agent -g agent /nix

# サンドボックス環境内での標準的な非特権ユーザー agent ユーザーを使用する
USER agent

ENV USER=agent \
    HOME=/home/agent

# Nix を agent ユーザー用にインストール
RUN curl -fsSL https://nixos.org/nix/install \
    | sh -s -- --no-daemon

# Docker の RUN や非対話シェルでも Nix を使用可能にする
ENV PATH="/home/agent/.nix-profile/bin:${PATH}"

COPY --chown=agent:agent devbox.json ./devbox.json
COPY --chown=agent:agent devbox.lock ./devbox.lock

# サンドボックス環境内であることを示す環境変数を設定
ENV IN_SANDBOX=1

# Devbox が使えるか確認し、不要な Nix ストアを削除
# この時点では USER agent
RUN devbox version \
    && nix-store --gc

ENV PATH="/home/agent/.local/bin:${PATH}"

# ベースイメージに定義されている Codex CLI 起動コマンドを devbox で実行する
CMD ["devbox", "run", "codex"]
