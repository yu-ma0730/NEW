#!/usr/bin/env python3
"""SNS投稿の機械チェック。

使い方: python3 sns_check.py <媒体> <本文.mdのパス>
媒体: x / youtube / shorts / instagram / threads / substack / facebook
×が1つでもあれば終了コード1、無ければ0を返す。
"""
import re
import sys
from pathlib import Path

PLATFORMS = {"x", "youtube", "shorts", "instagram", "threads", "substack", "facebook"}
URL_RE = re.compile(r"https?://\S+")
PLACEHOLDER_RE = re.compile(r"〔[^〕]*〕")
AI_PHRASES = [
    "いかがでしたか", "と言えるでしょう", "ではないでしょうか", "について解説します",
    "について詳しく見ていきましょう", "結論から言うと、", "重要なポイントは",
]

# X の重み付き文字数（twitter-text v3 の考え方を簡略化）。
# 下の範囲は1、それ以外（日本語・絵文字など）は2、URLは23。
X_LIGHT_RANGES = [(0x0000, 0x10FF), (0x2000, 0x200D), (0x2010, 0x201F), (0x2032, 0x2037)]


def x_weighted_len(text: str) -> int:
    total = 0
    for url in URL_RE.findall(text):
        total += 23
    text = URL_RE.sub("", text)
    for ch in text:
        cp = ord(ch)
        total += 1 if any(a <= cp <= b for a, b in X_LIGHT_RANGES) else 2
    return total


def threads_len(text: str) -> int:
    # 絵文字（U+1F000 以上と U+2600〜U+27BF）は UTF-8 のバイト数で数える
    n = 0
    for ch in text:
        cp = ord(ch)
        n += len(ch.encode("utf-8")) if cp >= 0x1F000 or 0x2600 <= cp <= 0x27BF else 1
    return n


def split_segments(body: str):
    parts = re.split(r"^\s*---\s*$", body, flags=re.MULTILINE)
    return [p.strip() for p in parts if p.strip()]


def sentence_endings(body: str):
    sentences = [s.strip() for s in re.split(r"[。！？!?\n]", body) if len(s.strip()) >= 4]
    return [s[-2:] for s in sentences]


def check(platform: str, body: str):
    results = []  # (ok, 項目, 詳細)
    segs = split_segments(body)

    if platform == "x":
        for i, s in enumerate(segs, 1):
            n = x_weighted_len(s)
            results.append((n <= 280, f"Xの長さ（{i}本目）", f"重み付き {n}/280"))
        if segs and URL_RE.search(segs[0]) and len(segs) == 1:
            results.append((False, "リンクの置き場所", "Xのリンクは本文でなく追いリプ（--- の後）に置く"))
    elif platform == "threads":
        for i, s in enumerate(segs, 1):
            n = threads_len(s)
            results.append((n <= 500, f"Threadsの長さ（{i}本目）", f"{n}/500"))
    elif platform == "instagram":
        caption = next((s for s in segs if s.startswith("キャプション")), None)
        if caption is not None:
            n = len(caption.split("\n", 1)[1]) if "\n" in caption else 0
            results.append((n <= 2200, "キャプションの長さ", f"{n}/2200"))
            tags = len(re.findall(r"#\S+", caption))
            results.append((tags <= 30, "ハッシュタグの数", f"{tags}/30"))
            slides = len(segs) - 1
        else:
            slides = len(segs)
        results.append((slides <= 20, "カルーセルの枚数", f"{slides}/20"))
    elif platform == "youtube":
        m = re.search(r"^タイトル[:：]\s*(.+)$", body, flags=re.MULTILINE)
        if m:
            n = len(m.group(1).strip())
            results.append((n <= 100, "タイトルの長さ", f"{n}/100"))
        else:
            results.append((False, "タイトルの行", "1行目に「タイトル: ...」がない"))
        m = re.search(r"^概要欄[:：]?\s*$(.*)", body, flags=re.MULTILINE | re.DOTALL)
        if m:
            n = len(m.group(1).strip())
            results.append((n <= 5000, "概要欄の長さ", f"{n}/5000"))
    elif platform == "facebook":
        if URL_RE.search(body):
            results.append((False, "リンクの置き場所", "Facebookのリンクは本文でなくコメント欄へ"))

    found = [p for p in AI_PHRASES if p in body]
    results.append((not found, "AIっぽい決まり文句", "、".join(found) if found else "なし"))

    ends = sentence_endings(body)
    triple = next((ends[i] for i in range(len(ends) - 2) if ends[i] == ends[i + 1] == ends[i + 2]), None)
    results.append((triple is None, "同じ語尾の3連続", f"「…{triple}」が3回続く" if triple else "なし"))

    blanks = PLACEHOLDER_RE.findall(body)
    return results, blanks


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in PLATFORMS:
        print(__doc__)
        return 2
    platform, path = sys.argv[1], Path(sys.argv[2])
    if not path.is_file():
        print(f"ファイルが見つかりません: {path}")
        return 2
    results, blanks = check(platform, path.read_text(encoding="utf-8"))
    print(f"| 項目 | ○× | 詳細 |\n|---|---|---|")
    for ok, name, detail in results:
        print(f"| {name} | {'○' if ok else '×'} | {detail} |")
    print("\n空欄の一覧: " + ("、".join(blanks) if blanks else "なし"))
    failed = sum(1 for ok, _, _ in results if not ok)
    print(f"\n判定: {'合格' if failed == 0 else f'×が{failed}個'}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
