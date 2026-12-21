#!/usr/bin/env bash

#######################################################################################################################
# Codex のプロジェクト用プラグインをセットアップするスクリプト
#
# プロジェクトのカタログから、ローカルのマーケットプレイス名と必要なプラグインを読み取ります。
# 同じ Codex ホームを使う起動が重なっても、登録確認からインストールまでが並行しないようロックします。
# マーケットプレイスが未登録の場合は登録します。同じ名前が別の場所に登録済みの場合は、
# 意図しない場所からプラグインを入れないよう停止します。
# 登録先を確認できたら、カタログにある未インストールのプラグインだけを追加します。
#######################################################################################################################

set -euo pipefail

# 1. プロジェクトルートに移動し、Codex ホーム単位でロックする。
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../../"
project_root=$(pwd -P)
catalog=.agents/plugins/marketplace.json

# カタログが未作成なら、プラグイン設定をスキップする。
if [[ ! -e "$catalog" ]]; then
    exit 0
fi

# 同じ Codex ホームを使う起動間で、状態確認からインストールまでを直列化する。
codex_state_dir=${CODEX_HOME:-"$HOME/.codex"}
mkdir -p -- "$codex_state_dir"
exec 9>"$codex_state_dir/codex-plugin-setup.lock"
flock -x 9

# 2. マーケットプレイスの登録先を確認し、未登録の場合だけ追加する。
marketplace=$(jq -er '.name | select(type == "string" and length > 0)' "$catalog")
registered_marketplaces=$(codex plugin marketplace list --json)
registered_root=$(jq -r --arg name "$marketplace" '
  if (.marketplaces | type) != "array" then error("Invalid marketplace list")
  else [.marketplaces[] | select(.name == $name)] |
    if length == 0 then ""
    elif length == 1 and (.[0].root | type) == "string" then .[0].root
    else error("Invalid marketplace root")
    end
  end
' <<<"$registered_marketplaces")

if [[ -z "$registered_root" ]]; then
    codex plugin marketplace add "$project_root"
elif [[ "$registered_root" != "$project_root" ]]; then
    printf 'Codex marketplace %s is registered at a different root: %s\n' "$marketplace" "$registered_root" >&2
    exit 1
fi

# 3. カタログとインストール済み一覧を照合し、不足分だけ追加する。
plugins=$(codex plugin list --marketplace "$marketplace" --json)
missing_plugins=$(jq -r --arg marketplace "$marketplace" --slurpfile catalog "$catalog" '
  if (.installed | type) != "array" or any(.installed[]; (.pluginId | type) != "string")
  then error("Invalid installed plugin list")
  else [.installed[].pluginId] as $installed |
    $catalog[0].plugins[].name + "@" + $marketplace |
    select(. as $id | $installed | index($id) == null)
  end
' <<<"$plugins")

if [[ -n "$missing_plugins" ]]; then
    while IFS= read -r plugin_id; do
        codex plugin add "$plugin_id"
    done <<<"$missing_plugins"
fi
