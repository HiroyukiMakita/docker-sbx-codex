#!/usr/bin/env bash

#######################################################################################################################
# GNOME Keyring のロックを解除するスクリプト
# 
# GNOME Keyring は、Linux上でアプリのパスワードやAPIキーなどを保管し、必要なアプリへ渡す仕組みです。 
# [GNOME公式説明](https://wiki.gnome.org/Projects/GnomeKeyring)
# 
# `sbx` は Linux では、この仕組みを使って認証情報を保存・取得します。GitHubやOpenAI向けに登録した認証情報も対象です。
# [Docker公式説明](https://docs.docker.com/ai/sandboxes/configuration/credentials/#where-secrets-are-stored)
# 
# ロック中は、保存された認証情報をアプリが読み出せません。 そのため、認証情報が必要な `sbx` の処理が進めなくなります。
# このスクリプトは、GNOME Keyring がロックされている場合に解除するためのものです。
#######################################################################################################################


# パスワードを実行ログに出さない。
set +x
set -euo pipefail

keyring_state() {
  gdbus call --session --timeout 5 \
    --dest org.freedesktop.secrets \
    --object-path /org/freedesktop/secrets/collection/login \
    --method org.freedesktop.DBus.Properties.Get \
    org.freedesktop.Secret.Collection Locked
}

# ロック中の場合だけ解除する。キーリングがない場合などは sbx の標準処理に任せる。
if [[ "$(keyring_state 2>/dev/null)" == '(<true>,)' ]]; then
  printf '%s\n' \
    'ホストの login キーリングがロックされています。' \
    '端末のキーリング管理画面で「ログイン」を解除し、make exec-sbx を再実行してください。' >&2
  exit 1
fi
