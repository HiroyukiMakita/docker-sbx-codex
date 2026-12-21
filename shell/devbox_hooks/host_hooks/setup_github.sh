#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../../.env

# sbx secret に github 認証情報がない場合に設定する
if ! sbx secret ls --sandbox "$SANDBOX_NAME" --quiet | grep -Fxq -- "github"; then
  echo "GitHub CLI 認証情報が設定されていません。設定します。"
  sbx secret set github \
    --sandbox "$SANDBOX_NAME" \
    --command 'gh auth token'
fi
