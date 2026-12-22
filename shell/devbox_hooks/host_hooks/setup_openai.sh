#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

source ../../../.env

# sbx secret に openai 認証情報がない場合に設定する
# OpenAI OAuth はホストのグローバル認証を使う。
# ※ OAuth は global のみ使用可能
# 一覧が読めない場合は、原因を確認できるように起動を止める。
if ! openai_secrets=$(sbx secret ls --global --service openai --quiet); then
  printf '%s\n' 'OpenAI の認証情報を確認できませんでした。' >&2
  exit 1
fi

# 一覧の取得に成功し、未登録だった場合だけ OAuth 認証を始める。
if ! grep -Fxq -- openai <<< "$openai_secrets"; then
  printf '%s\n' 'OpenAI の OAuth 認証を設定してください。'
  sbx secret set openai --oauth
fi
