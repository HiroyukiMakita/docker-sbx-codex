#!/usr/bin/env bash


# devbox 実行時、サンドボックス環境で実行したい処理をここに記述する

if [ -f "$DEVBOX_PROJECT_ROOT/shell/devbox_hooks/sbx_hooks/setup_codex_plugins.sh" ]; then
  "$DEVBOX_PROJECT_ROOT/shell/devbox_hooks/sbx_hooks/setup_codex_plugins.sh" || echo 'Codex プラグインの初期化に失敗しました。' >&2
fi
uv sync