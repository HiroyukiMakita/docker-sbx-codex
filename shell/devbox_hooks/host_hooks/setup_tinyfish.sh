#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../../.env

# ホストに tinyfish の MCP 登録がなければ追加する
mcp_servers="$(sbx mcp ls --quiet)"

if ! grep -Fxq 'tinyfish' <<< "$mcp_servers"; then
    # --skip-auth は登録時の OAuth 認証フローを開始しないための指定
    sbx mcp add tinyfish \
        --url https://agent.tinyfish.ai/mcp \
        --header 'Authorization: Bearer ${api-key}' \
        --skip-auth
fi

# MCP用のAPIキーがなければ、対話入力してホストに保存する
secret_names="$(sbx secret ls --global --quiet)"

if ! grep -Fxq 'mcp:tinyfish:api-key' <<< "$secret_names"; then
    echo "tinyfish のAPIキーを設定してください"
    sbx secret set mcp:tinyfish:api-key
fi

# 登録したMCPを対象Sandboxに接続する
sbx mcp load tinyfish --sandbox "$SANDBOX_NAME"