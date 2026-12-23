"""Codex が外部 MCP に送信する前に、ツールの引数をローカルで検査する。"""

import json
import re
import subprocess
import sys
import unicodedata


TOOL_DESTINATIONS = {
    "mcp__mcp_gateway__search": "TinyFish",
    "mcp__mcp_gateway__fetch_content": "TinyFish",
    "mcp__context7__resolve_library_id": "Context7",
    "mcp__context7__query_docs": "Context7",
}
# 大量のコードや会話を誤送信しないよう、フックが受け取る JSON 全体を 256 KiB に制限する。
# Betterleaks 単体では 16 MiB のダミー入力でも検知できたが、これは製品の上限ではない。
# 正常な検索・取得がサイズ超過で止まる場合は、実測に基づいて見直す。
MAX_INPUT_BYTES = 256 * 1024
LEAK_EXIT_CODE = 13


def deny(message):
    print(message, file=sys.stderr)
    return 2


def argument_text(value):
    """文字列の先頭や末尾に一致するルールでも検知できるように、各文字列を取り出す。"""
    if isinstance(value, str):
        yield value
    elif isinstance(value, list):
        for item in value:
            yield from argument_text(item)
    elif isinstance(value, dict):
        for key, item in value.items():
            yield key
            yield from argument_text(item)


def detection_summary(report):
    """マスク済みの検査結果から重複を除いたルール ID を取り出す。"""
    try:
        findings = json.loads(report)
    except ValueError:
        return "検知の内訳を取得できませんでした。"
    if not isinstance(findings, list) or not findings:
        return "検知の内訳を取得できませんでした。"

    rules = set()
    for finding in findings:
        rule = finding.get("RuleID") if isinstance(finding, dict) else None
        if not isinstance(rule, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,80}", rule):
            rule = "unknown"
        rules.add(rule)

    details = ", ".join(sorted(rules)[:5])
    if len(rules) > 5:
        details += ", ほか"
    return f"Betterleaks の検知ルール（{details}）。"


def main():
    destination = "外部 MCP"
    try:
        raw = sys.stdin.buffer.read(MAX_INPUT_BYTES + 1)
        if len(raw) > MAX_INPUT_BYTES:
            return deny("外部 MCP の入力が検査上限を超えました。")
        event = json.loads(raw)
        destination_name = TOOL_DESTINATIONS.get(event["tool_name"])
        if destination_name is None:
            return deny("許可されていない MCP ツールです。")
        destination = destination_name
        arguments = event["tool_input"]
        if not isinstance(arguments, dict):
            return deny(f"{destination} の引数を検査できませんでした。")

        original = "\n".join([json.dumps(arguments, ensure_ascii=False), *argument_text(arguments)])
        # NFKC で全角英数字などの表記揺れを揃え、元の文字列と両方を検査する。
        # これにより、トークンの一部が全角になっていても検知漏れを減らせる。
        normalized = unicodedata.normalize("NFKC", original)
        scan_input = original if normalized == original else f"{original}\n{normalized}"
        result = subprocess.run(
            [
                "betterleaks",
                "stdin",
                "--no-banner",
                "--redact=100",
                "--ignore-gitleaks-allow",
                "--report-format",
                "json",
                "--report-path",
                "-",
                "--exit-code",
                str(LEAK_EXIT_CODE),
            ],
            input=scan_input.encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=5,
            check=False,
        )
    except FileNotFoundError:
        return deny(f"{destination} への送信を停止しました。フックから Betterleaks が見つかりません。")
    except PermissionError:
        return deny(f"{destination} への送信を停止しました。フックから Betterleaks を実行する権限がありません。")
    except subprocess.TimeoutExpired:
        return deny(f"{destination} への送信を停止しました。Betterleaks の検査が時間切れになりました。")
    except OSError as error:
        return deny(f"{destination} への送信を停止しました。検査の入出力エラー（errno={error.errno}）。")
    except (ValueError, TypeError, KeyError, RecursionError) as error:
        return deny(f"{destination} への送信を停止しました。フック入力を処理できません（{type(error).__name__}）。")

    if result.returncode == LEAK_EXIT_CODE:
        return deny(
            f"秘密情報の可能性があるため、{destination} への送信を止めました。\n"
            + detection_summary(result.stdout)
        )
    if result.returncode != 0:
        return deny(f"{destination} への送信を停止しました。Betterleaks の検査に失敗しました。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
