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

# 一覧取得の失敗を「未作成」と誤判定しないよう、名前の取得と完全一致の判定を分ける。
sandbox_names=$(sbx ls -q) || exit 1
if ! grep -Fxq -- "$SANDBOX_NAME" <<< "$sandbox_names"; then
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

    # WSL 側で編集した内容がサンドボックス内の同ファイルで反映されない現象が起きたので、
    # WSL 側の編集をサンドボックス内に反映するため、VirtioFS のキャッシュ設定（DOCKER_SANDBOXES_ENABLE_VIRTIOFS_CACHE）を無効にする。
    # https://docs.docker.com/ai/sandboxes/troubleshooting/#filesystem-operations-are-slow-in-large-repositories
    DOCKER_SANDBOXES_ENABLE_VIRTIOFS_CACHE=0 \
    DOCKER_SANDBOXES_DOCKER_SIZE=${DOCKER_SANDBOXES_DOCKER_SIZE:-30g} \
    sbx env create \
      --name "$SANDBOX_NAME" \
      --env-args-file "$args_file"
  )
else
  # 同名の既存サンドボックスを再利用する前に、一覧から主ワークスペースを取得する。
  sandboxes=$(sbx ls --json) || exit 1
  workspace=$(jq -er --arg name "$SANDBOX_NAME" '
    map(select(.name == $name))
    | if length == 0 then "" else .[0].workspaces[0] // error("作業先が不明") end
  ' <<< "$sandboxes") || exit 1

  if [[ -n "$workspace" ]]; then
    # シンボリックリンクを解決した実パスで、現在のプロジェクトと既存の作業先を比較する。
    current=$(pwd -P)
    existing=$(cd -- "$workspace" && pwd -P) || exit 1
    # 別の作業先なら、サンドボックスへの認証設定や接続に進む前に停止する。
    [[ "$existing" == "$current" ]] || {
      printf '同名のサンドボックスは別の作業先を使用中です: %s\n' "$existing" >&2
      exit 1
    }
  fi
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
