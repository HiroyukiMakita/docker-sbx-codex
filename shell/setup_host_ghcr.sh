#!/usr/bin/env bash

# WSLホストの Docker CLI を、イメージの公開に備えて GHCR にログインさせる。
# リポジトリのルートから実行する。未ログインの場合はブラウザー認証を開始する。
set -euo pipefail

# GitHub CLI にログインしていなければ、ブラウザー認証でログインする。
if ! gh auth status --hostname github.com >/dev/null 2>&1; then
    gh auth login --hostname github.com --web --scopes write:packages
fi

# GHCR への公開に必要な write:packages を確認する。
# 認証状態は標準エラーにも出るため、2>&1 でまとめて grep に渡す。
# 権限を確認できなければ、GitHub のブラウザー認証で追加を求める。
if ! gh auth status --hostname github.com 2>&1 | grep -E "Token scopes:.*'write:packages'" >/dev/null; then
    gh auth refresh --hostname github.com --scopes write:packages
fi

# GitHub CLI と Docker は認証を別々に管理する。
# 現在の GitHub ユーザー名を取得し、そのトークンを標準入力で Docker に渡す。
github_user=$(gh api --hostname github.com user --jq '.login')
gh auth token --hostname github.com |
    docker login ghcr.io --username "$github_user" --password-stdin
