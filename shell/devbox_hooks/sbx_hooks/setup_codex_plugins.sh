#!/usr/bin/env bash
set -euo pipefail

# チームで共有するのはカタログ。プラグイン本体は各サンドボックスの Codex に導入する。

# どこから実行しても、スクリプトの位置を基準にプロジェクト直下のカタログを読む。
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../../"
project_root="$(pwd -P)"
catalog="$project_root/.agents/plugins/marketplace.json"

# カタログをまだ用意していないプロジェクトでは何もしない。
[[ -e "$catalog" ]] || exit 0

# 同じ Codex ホームを使うターミナルを同時に開いても、二重に導入しないようにする。
codex_home=${CODEX_HOME:-"$HOME/.codex"}
mkdir -p -- "$codex_home"
# ファイル記述子 9 でロックを取り、このシェルが終了するまで他のセットアップを待たせる。
exec 9>"$codex_home/codex-plugin-setup.lock"
flock -x 9

# 1. 登録前に全件を確認する。固定コミットがないまま最新版を取得するのを防ぐ。
marketplace=$(jq -er '.name | strings | select(length > 0)' "$catalog")

# 1行につき「プラグイン名@マーケットプレイス名」と「固定コミット」の2列にする。
catalog_plugins=$(jq -r --arg marketplace "$marketplace" '
    .plugins[] |
    (.name + "@" + $marketplace) as $id |
    if (.source.sha | type == "string" and test("^[0-9a-f]{40}\\z")) then
        [$id, .source.sha] | @tsv
    else
        error("Invalid or missing source.sha for " + $id)
    end
' "$catalog")
[[ -n "$catalog_plugins" ]] || exit 0

# 2. サンドボックス内の Codex に、このプロジェクトのカタログを登録する。
# Codex が認識しているマーケットプレイスの一覧から、同名のカタログのルートを探す。
registered_root=$(
    codex plugin marketplace list --json |
        jq -r --arg name "$marketplace" '.marketplaces[] | select(.name == $name) | .root'
)

if [[ -z "$registered_root" ]]; then
    # Codex は指定したディレクトリの下で .agents/plugins/marketplace.json を探す。
    # ローカルの参照先を登録するだけで、カタログやプロジェクトを外部に公開しない。
    codex plugin marketplace add "$project_root"
elif [[ "$registered_root" != "$project_root" ]]; then
    # 別プロジェクトの同名カタログから誤って導入しないよう、登録先を上書きせずに止める。
    printf 'Codex marketplace %s is registered at a different root: %s\n' "$marketplace" "$registered_root" >&2
    exit 1
fi

# Codex の一覧からは、このマーケットプレイスで導入済みのプラグイン ID だけを取り出す。
# 一覧の SHA はカタログの指定値なので、実際に導入した版の判定には使えない。
installed_ids=$(
    codex plugin list --marketplace "$marketplace" --json |
        jq -r '.installed[].pluginId'
)

# 3. 未導入のプラグインを追加し、固定コミットが変わったものを更新する。
# 前回の導入に成功したコミットは、サンドボックス内の Codex ホームに ID ごとに保存する。
revision_dir="$codex_home/plugin-setup-revisions"
while IFS=$'\t' read -r plugin_id target_sha; do
    # ID は記録ファイルの名前にも使うため、パス区切りなどを受け付けない。
    if [[ ! "$plugin_id" =~ ^[A-Za-z0-9._-]+@[A-Za-z0-9._-]+$ ]]; then
        printf 'Invalid plugin identifier in %s: %s\n' "$catalog" "$plugin_id" >&2
        exit 1
    fi
    revision_file="$revision_dir/$plugin_id"
    # ID を行単位で完全一致させる。手動で削除されていたら、記録があっても再導入する。
    if grep -Fxq -- "$plugin_id" <<<"$installed_ids"; then
        # 前回の導入に成功したコミットと同じなら更新は不要。
        if [[ -f "$revision_file" && $(<"$revision_file") == "$target_sha" ]]; then
            continue
        fi
    fi

    # カタログの source から本体を取得して導入する。Ponytail の場合は GitHub に接続する。
    codex plugin add "$plugin_id"

    # 成功したときだけ記録を更新する。失敗時は set -e で終了し、次回起動時に再試行する。
    mkdir -p -- "$revision_dir"
    printf '%s\n' "$target_sha" >"$revision_file"
done <<<"$catalog_plugins"
