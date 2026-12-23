#!/usr/bin/env bash


# カタログがなければセットアップ側でスキップする。導入に失敗した場合はシェルを開かない。
if ! "$DEVBOX_PROJECT_ROOT/shell/devbox_hooks/sbx_hooks/setup_codex_plugins.sh"; then
  echo 'Codex プラグインの初期化に失敗したため、起動を中止します。' >&2
  exit 1
fi

# Python の依存関係は従来どおり、同期に失敗してもシェルから修復できるようにする。
uv sync --locked || echo 'Python の依存関係の同期に失敗しました。' >&2
