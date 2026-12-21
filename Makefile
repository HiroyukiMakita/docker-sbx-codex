envfile = .env
include $(envfile)

##############################################################################################################################
# parallel counts
##############################################################################################################################
JOBS = 1
ifeq ($(shell uname),Linux)
# Linux
	JOBS = `grep cpu.cores /proc/cpuinfo | sort -u | sed 's/[^0-9]//g'`
else ifeq ($(shell uname),Darwin)
# MacOS
	JOBS = `sysctl -a machdep.cpu | grep machdep.cpu.core_count | sed 's/[^0-9]//g'`
endif

##############################################################################################################################
# パターンルール
##############################################################################################################################

.PHONY: FORCE
FORCE:

install-skill/%: FORCE
	@IS_SKIP_INIT=1 devbox run -- bash ./shell/install_skills.sh "$*"

##############################################################################################################################
# プロジェクト管理者がチームメンバーに展開する前に初期環境構築で使うターゲット
##############################################################################################################################

REPO_NAME := $(shell basename `git rev-parse --show-toplevel`)
REPO_OWNER = $(shell IS_SKIP_INIT=1 devbox run gh repo view --json owner --jq '.owner.login')
SBX_IMAGE_NAME_LOWER := $(shell echo "$(SBX_IMAGE_NAME)" | tr '[:upper:]' '[:lower:]')

# サンドボックスのイメージをビルドする
build-sbx:
	@echo "-j${JOBS}"
	@# REPO_OWNER に大文字が入ってたりすると「repository name must be lowercase」エラーが出るので小文字を使う
	@echo "org.opencontainers.image.source=https://github.com/$(REPO_OWNER)/$(REPO_NAME)"
	@docker build \
		--label "org.opencontainers.image.source=https://github.com/$(REPO_OWNER)/$(REPO_NAME)" \
		-t $(SBX_IMAGE_NAME_LOWER) \
		.

# GHCRに公開する
publish-sbx:
	@# Devbox 内の GitHub CLI を使ってホストの docker を GHCR にログインさせるスクリプトを実行
	@IS_SKIP_INIT=1 devbox run -- ./shell/setup_host_ghcr.sh
	@# REPO_OWNER に大文字が入ってたりすると「repository name must be lowercase」エラーが出るので小文字を使う
	@# サンドボックスイメージを GHCR にプッシュする
	@docker push "$(SBX_IMAGE_NAME_LOWER)"
	@echo "公開したパッケージは、「Connect Repository」ボタンでリポジトリに紐づけできます: \033[34m$(shell echo "https://github.com/users/$(REPO_OWNER)/packages/container/package/$(SANDBOX_NAME)")\033[0m"


# プロジェクト用の Codex スキルを追加する。
install-skills:
	@make install-skill/anthropics/skills@skill-creator
	@make install-skill/oracle/skills@db
	@IS_SKIP_INIT=1 devbox run -- playwright cli install --skills=agents

##############################################################################################################################
# 日常的に利用するターゲット
##############################################################################################################################

# lefthook の初期化
init-lefthook:
	@IS_SKIP_INIT=1 devbox run init-lefthook

# サンドボックスを起動（サンドボックスがなければ作成）して入り、devbox shell を起動する
exec-sbx:
	@mkdir -p "$(CODEX_SESSION_STORE)"
	@devbox run exec-sbx
