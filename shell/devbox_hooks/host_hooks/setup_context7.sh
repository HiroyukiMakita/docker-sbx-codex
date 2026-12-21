#!/usr/bin/env bash
# 秘密がシェルの実行トレースに出ないようにする
set +x
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../../.env

# sbx secret に sbx-context7-placeholder がない場合に設定する

if ! sbx secret list --sandbox "$SANDBOX_NAME" --host context7.com | grep -q "sbx-context7-placeholder"; then
    read -rsp 'Context7 APIキーを設定してください: ' context7_secret
    printf '\n'

    sbx secret set-custom \
    --sandbox "$SANDBOX_NAME" \
    --host context7.com \
    --header Authorization \
    --env CONTEXT7_API_KEY \
    --placeholder sbx-context7-placeholder \
    --value "$context7_secret"

    unset context7_secret
fi
