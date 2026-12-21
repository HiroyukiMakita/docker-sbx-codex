#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../../.env

# sbx secret に openai 認証情報がない場合に設定する
# ※ OAuth は global のみ使用可能
if ! sbx secret list | grep -q openai; then
  echo "OpenAI 認証情報が設定されていないため、設定を行ってください。"
  sbx secret set openai --oauth
fi
