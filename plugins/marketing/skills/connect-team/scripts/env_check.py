#!/usr/bin/env python3
"""API・MCP接続の安全チェック。キーの「値」は一切表示しない。

使い方:
  python3 env_check.py                  # 全体の安全チェック
  python3 env_check.py --keys A B C     # 指定したキーが .env で設定済みかだけを見る
作業フォルダ（プロジェクトの一番上）で実行する。
"""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path.cwd()


def env_keys(path: Path):
    """.env からキー名と「値が入っているか」だけを読む。値は返さない。"""
    keys = {}
    if not path.is_file():
        return keys
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        name, _, value = line.partition("=")
        name = name.replace("export ", "").strip()
        keys[name] = bool(value.strip().strip('"').strip("'"))
    return keys


def git(*args):
    try:
        r = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True)
        return r.returncode, r.stdout.strip()
    except FileNotFoundError:
        return 127, ""


def deny_has_env():
    for name in ("settings.json", "settings.local.json"):
        p = ROOT / ".claude" / name
        if not p.is_file():
            continue
        try:
            deny = json.loads(p.read_text(encoding="utf-8")).get("permissions", {}).get("deny", [])
        except (json.JSONDecodeError, AttributeError):
            continue
        if any(".env" in rule for rule in deny):
            return True
    return False


def rule_file_has_safety():
    for name in ("CLAUDE.md", "AGENTS.md"):
        p = ROOT / name
        if p.is_file() and "APIキー" in p.read_text(encoding="utf-8", errors="replace"):
            return True
    return False


def main():
    env = ROOT / ".env"
    if len(sys.argv) > 2 and sys.argv[1] == "--keys":
        keys = env_keys(env)
        print("| キー名 | 状態 |\n|---|---|")
        for k in sys.argv[2:]:
            print(f"| {k} | {'設定済み' if keys.get(k) else '未設定'} |")
        return 0 if all(keys.get(k) for k in sys.argv[2:]) else 1

    ignored = git("check-ignore", "-q", ".env")[0] == 0
    tracked = bool(git("ls-files", ".env")[1])
    keys = env_keys(env)
    rows = [
        (".env がある", "はい" if env.is_file() else "いいえ", "" if env.is_file() else "キーを使う時に作る"),
        (".env が .gitignore に入っている", "はい" if ignored else "いいえ", "" if ignored else ".gitignore に .env を足す"),
        (".env が Git に登録されていない", "いいえ（危険）" if tracked else "はい", "git rm --cached .env と鍵の作り直し" if tracked else ""),
        (".env.example がある", "はい" if (ROOT / ".env.example").is_file() else "いいえ", ""),
        ("deny 設定（.env を読ませない）", "あり" if deny_has_env() else "なし", "" if deny_has_env() else ".claude/settings.json の permissions.deny に足す"),
        ("ルールファイルの安全の決まり", "あり" if rule_file_has_safety() else "なし", "" if rule_file_has_safety() else "CLAUDE.md に安全ルールを足す"),
        (".env のキー名", ", ".join(f"{k}={'設定済み' if v else '未設定'}" for k, v in keys.items()) or "なし", ""),
    ]
    print("| 項目 | 状態 | 次にやること |\n|---|---|---|")
    for r in rows:
        print("| " + " | ".join(r) + " |")
    return 1 if tracked or (env.is_file() and not ignored) else 0


if __name__ == "__main__":
    sys.exit(main())
