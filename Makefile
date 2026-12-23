##############################################################################################################################
# ホスト側で Devbox を開いていないターミナルからの実行を強制する
##############################################################################################################################

# Devbox 内やサンドボックス内からの二重起動を防ぐ
ifneq ($(strip $(DEVBOX_SHELL_ENABLED) $(filter 1,$(IN_SANDBOX))),)
$(error ホスト側で Devbox を開いていないターミナルから make を実行してください)
endif

##############################################################################################################################
# OS 判定
##############################################################################################################################

host_os := $(shell uname -s)

##############################################################################################################################
# 環境変数ファイルの読み込み
##############################################################################################################################

envfile = .env
env_scan_command = devbox run -- betterleaks dir --no-banner --redact=100 "$(envfile)"

# Linux では擬似端末で色を維持し、script -e で検査の終了コードを受け取る。
env_scan_with_pty = script -q -e -c 'stty -onlcr && $(env_scan_command)' /dev/null
env_scan = $(if $(filter Linux,$(host_os)),$(env_scan_with_pty),$(env_scan_command))

# .env を読み込む前に betterleaks で検査し、失敗した場合だけ診断を表示して落とす
env_scan_failed := $(shell \
	out=$$(IS_SKIP_INIT=1 $(env_scan) 2>&1) \
	|| { printf '%s' "$$out" | perl -0777 -pe 's/\R(?=(?:\s|\e\[[0-9;]*m)*\z)//g; $$_ .= "\n"' >&2; printf 'yes'; })
ifneq ($(env_scan_failed),)
$(error $(envfile) の秘密情報検査に失敗しました)
endif

include $(envfile)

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
	@# REPO_OWNER に大文字が入ってたりすると「repository name must be lowercase」エラーが出るので小文字を使う
	@echo "org.opencontainers.image.source=https://github.com/$(REPO_OWNER)/$(REPO_NAME)"
	@docker build \
		--no-cache \
		--label "org.opencontainers.image.source=https://github.com/$(REPO_OWNER)/$(REPO_NAME)" \
		-t $(SBX_IMAGE_NAME_LOWER) \
		.

# GHCRに公開する
publish-sbx:
	@# Devbox 内の GitHub CLI を使ってホストの docker を GHCR にログインさせるスクリプトを実行
	@IS_SKIP_INIT=1 devbox run -- ./shell/setup_host_ghcr.sh
	@# REPO_OWNER に大文字が入ってたりすると「repository name must be lowercase」エラーが出るので小文字を使う
	@# サンドボックスイメージを GHCR にプッシュする
	@# GHCR への初回公開時に push が denied で失敗することがあるため、5秒後に一度だけ再試行する
	@# 進捗はそのまま表示し、初回の標準エラーだけを変数に受け取る
	@exec 3>&1; \
	status=0; \
	err=$$(docker push "$(SBX_IMAGE_NAME_LOWER)" 2>&1 >&3) || status=$$?; \
	[ -z "$$err" ] || printf '%s\n' "$$err" >&2; \
	if [ "$$status" -ne 0 ] && printf '%s\n' "$$err" | grep -Fxq 'error from registry: denied'; then \
		echo "GHCR が公開を拒否したため、5秒後に一度だけ再試行します。" >&2; \
		sleep 5 && docker push "$(SBX_IMAGE_NAME_LOWER)"; \
	else \
		exit "$$status"; \
	fi
	@owner=$$(IS_SKIP_INIT=1 devbox run -- gh repo view --json owner --jq '.owner.login') && \
	printf '公開したパッケージは、「Connect Repository」ボタンでリポジトリに紐づけできます: \033[34mhttps://github.com/users/%s/packages/container/package/%s\033[0m\n' "$$owner" "$(SANDBOX_NAME)"

# 管理者が初回のロックファイルを作成する。
install-skills:
	@$(MAKE) install-skill/anthropics/skills@skill-creator

# 管理者がロック済みのプロジェクトスキルを更新する。
update-skills:
	@test -s skills-lock.json || { echo "先に make install-skills を実行してください。" >&2; exit 1; }
	@IS_SKIP_INIT=1 devbox run -- skills update --project --yes

# 既存のサンドボックスで、カタログにあるプラグインの導入を手動で再試行する。
install-plugins:
	@IS_SKIP_INIT=1 devbox run -- sbx exec "$(SANDBOX_NAME)" \
		bash ./shell/devbox_hooks/sbx_hooks/setup_codex_plugins.sh

##############################################################################################################################
# 日常的に利用するターゲット
##############################################################################################################################

# lefthook の初期化
init-lefthook:
	@IS_SKIP_INIT=1 devbox run init-lefthook

# チームのロックファイルから Codex スキルを復元する。
install-skills-from-lock:
	@test -s skills-lock.json || { echo "チームで共有する skills-lock.json がありません。管理者は make install-skills を実行してください。" >&2; exit 1; }
	@IS_SKIP_INIT=1 devbox run -- skills install --frozen-lockfile --agent codex

# スキルを復元し、履歴の保存先を用意してから、同名の Devbox スクリプトを実行する。
exec-sbx \
exec-sbx-codex:
	@if [ -f skills-lock.json ]; then $(MAKE) install-skills-from-lock; fi
	@mkdir -p "$(CODEX_SESSION_STORE)"
	@devbox run $@