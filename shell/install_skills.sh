#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || $1 != ?*@?* ]]; then
    printf '使い方: %s <配布元>@<スキル名>\n' "$0" >&2
    exit 2
fi

repository=${1%@*}
skill=${1##*@}

# 手元にファイルがあっても、ロックに記録されていなければチームで復元できない。
locked_source=""
if [[ -f skills-lock.json ]]; then
    locked_source=$(yq -er --arg name "$skill" '.skills[$name].source // ""' skills-lock.json)
fi

if [[ -z "$locked_source" ]]; then
    skills add "$repository" --skill "$skill" --project --agent codex --yes
elif [[ "$locked_source" != "$repository" ]]; then
    printf '%s は別の配布元でロックされています: %s\n' "$skill" "$locked_source" >&2
    exit 1
elif [[ ! -f ".agents/skills/$skill/SKILL.md" ]]; then
    # ロック済みの版を変えずに復元する。
    skills install --frozen-lockfile --agent codex
else
    printf 'スキルは導入済みです: %s\n' "$skill"
fi
