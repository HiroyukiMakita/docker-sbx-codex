#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../../.env

# sbx secret に github 認証情報がない場合に設定する
if ! sbx secret ls --sandbox "$SANDBOX_NAME" --quiet | grep -Fxq -- "github"; then

  # ホストの GitHub CLI がトークンを取得できるか確認する。
  if ! gh auth token --hostname github.com >/dev/null 2>&1; then
    printf '%s\n' \
    'ホストで次を実行してから再度試してください。' \
    '  IS_SKIP_INIT=1 devbox run -- gh auth login --hostname github.com' >&2
    exit 1
  fi

  echo "GitHub CLI 認証情報が設定されていません。設定します。"
  sbx secret set github \
    --sandbox "$SANDBOX_NAME" \
    --command 'gh auth token'
fi
