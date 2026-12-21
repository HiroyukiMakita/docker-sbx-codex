#!/usr/bin/env bash
# devbox 実行時、ホスト環境で実行したい処理をここに記述する

set +x
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../.env

cd "$DEVBOX_PROJECT_ROOT" || exit 1
host_hooks_dir="$DEVBOX_PROJECT_ROOT/shell/devbox_hooks/host_hooks"

# GHCR の設定
"$host_hooks_dir/setup_ghcr_host.sh"

# ${SANDBOX_NAME} という名前の sbx 環境が存在するか確認、なければ sbxenv.yaml から作成する（起動はしない）
# wsl 側で編集した内容がサンドボックス内の同ファイルで反映されない現象が起きたので、DOCKER_SANDBOXES_ENABLE_VIRTIOFS_CACHE を無効にしてみる
# https://docs.docker.com/ai/sandboxes/troubleshooting/#filesystem-operations-are-slow-in-large-repositories
if ! sbx ls | grep -Fq -- "$SANDBOX_NAME"; then
  (
    # sbxenv.yaml が宣言している引数名を取得する
    arg_names=$(yq -r '(.args // {}) | keys | .[]' sbxenv.yaml) || exit 1

    args_file=$(mktemp) || exit 1
    trap 'rm -f -- "$args_file"' EXIT

    # Devbox が .env から読み込んだ、展開済みの値を書き出す
    while IFS= read -r name; do
      if [[ -n "$name" ]] && value=$(printenv -- "$name"); then
        printf '%s=%s\n' "$name" "$value" >> "$args_file" || exit 1
      fi
    done <<< "$arg_names"

    DOCKER_SANDBOXES_ENABLE_VIRTIOFS_CACHE=0 \
    DOCKER_SANDBOXES_DOCKER_SIZE=${DOCKER_SANDBOXES_DOCKER_SIZE:-30g} \
    sbx env create \
      --name "$SANDBOX_NAME" \
      --env-args-file "$args_file"
  )
fi

# GHCR の設定
"$host_hooks_dir/setup_ghcr_sbx.sh"
# OpenAI の設定
"$host_hooks_dir/setup_openai.sh"
# GitHub の設定
"$host_hooks_dir/setup_github.sh"
# Context7 の設定
"$host_hooks_dir/setup_context7.sh"
# Tinyfish の設定
"$host_hooks_dir/setup_tinyfish.sh"
