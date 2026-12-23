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

host_os=$(uname -s)

keyring_is_locked() {
  case "$host_os" in
    Linux)
      local state
      state=$(gdbus call --session --timeout 5 \
        --dest org.freedesktop.secrets \
        --object-path /org/freedesktop/secrets/collection/login \
        --method org.freedesktop.DBus.Properties.Get \
        org.freedesktop.Secret.Collection Locked) || return 1
      [[ "$state" == '(<true>,)' ]]
      ;;
    Darwin) return 1 ;; # TODO: キーチェーンのロック判定
    *) return 1 ;;
  esac
}

request_unlock() {
  case "$host_os" in
    Linux)
      # 入力方法は Secret Service に任せる。
      timeout 50s uv run --no-project --no-config --with secretstorage==3.3.3 python - >/dev/null 2>&1 <<'PYTHON' &
from secretstorage import Collection, dbus_init

Collection(dbus_init(), "/org/freedesktop/secrets/collection/login").unlock()
PYTHON
      ;;
    Darwin) : ;; # TODO: キーチェーンの解除要求
  esac
}

# ロック状態を確認できない場合は sbx の標準処理に任せる。
if keyring_is_locked 2>/dev/null; then
  if [[ -t 0 && -t 1 ]]; then
    # 起動処理が固まらないよう、解除要求だけ出して完了は待たない。
    request_unlock
  fi

  printf '%s\n' \
    'ホストの login キーリングがロックされています。' \
    'ホストで「ログイン」キーリングを解除してから再実行してください。' >&2
  exit 1
fi
