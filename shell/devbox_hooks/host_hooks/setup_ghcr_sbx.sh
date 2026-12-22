#!/usr/bin/env bash
# 秘密がシェルの実行トレースに出ないようにする
set +x
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../../.env

# sbx secret にサンドボックス指定の ghcr 認証情報がない場合に設定する
if ! sbx secret ls --sandbox "$SANDBOX_NAME" --json | jq -e 'any(.. | objects; .type == "registry" and .name == "ghcr.io")' >/dev/null; then
  printf 'GitHub の ghcr.io 用認証情報（サンドボックス用）を設定します。\n'
  read -rp 'GitHubユーザー名: ' ghcr_username
  read -rsp 'repo, read:packages 権限を付けた Personal access token（classic） を入力してください: ' ghcr_token
  printf '\n'

  printf '%s' "$ghcr_token" | sbx secret set \
    --registry ghcr.io \
    --username "$ghcr_username" \
    --password-stdin \
    --force \
    --sandbox "$SANDBOX_NAME"

  unset ghcr_token
fi
