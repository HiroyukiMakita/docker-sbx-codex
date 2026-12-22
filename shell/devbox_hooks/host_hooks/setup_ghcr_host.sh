#!/usr/bin/env bash
# 秘密がシェルの実行トレースに出ないようにする
set +x
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../../.env

# sbx secret に (host only) ghcr 認証情報がない場合に設定する
if ! sbx secret ls --json | jq -e 'any(.. | objects; .type == "registry" and .name == "ghcr.io" and .scope == "host-only")' >/dev/null; then
  printf 'GitHub の ghcr.io 用認証情報（host only）を設定します。\n'
  read -rp 'GitHubユーザー名: ' ghcr_username
  read -rsp 'read:packages 権限を付けた Personal access token（classic） を入力してください: ' ghcr_token
  printf '\n'

  printf '%s' "$ghcr_token" | sbx secret set \
    --registry ghcr.io \
    --username "$ghcr_username" \
    --password-stdin \
    --force
  unset ghcr_token
fi
