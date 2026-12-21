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
if [ "$(keyring_state 2>/dev/null)" != '(<true>,)' ]; then
  exit 0
fi

echo 'GNOME Keyring がロックされています。' >&2
IFS= read -rs -p 'login キーリングのパスワード: ' keyring_password </dev/tty
printf '\n' >&2
# systemd 管理のデーモンとの競合を防ぐ。
if systemctl --user is-active --quiet gnome-keyring-daemon.socket 2>/dev/null; then
  systemctl --user stop gnome-keyring-daemon.service gnome-keyring-daemon.socket
fi
# 既存のデーモンを置き換え、端末から切り離して起動する。
printf '%s' "$keyring_password" | gnome-keyring-daemon --daemonize --replace --unlock >/dev/null
unset keyring_password

# パスワード違いでもコマンドが成功する場合があるため再確認する。
if [ "$(keyring_state)" != '(<false>,)' ]; then
  echo 'GNOME Keyring を解除できませんでした。初期化を中断します。' >&2
  exit 1
fi
