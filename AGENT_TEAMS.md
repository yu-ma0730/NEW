# AIエージェントチームの使い方（プラグイン「marketing」）

2つのチームは、Claude Code のプラグイン **marketing**（マーケティング）にまとめてあります。
場所: `plugins/marketing/`（マーケットプレイスの登録ファイル: `.claude-plugin/marketplace.json`）

## 入れ方（最初の1回だけ）
このフォルダで、ターミナルから次の2つを順に実行します。

```bash
claude plugin marketplace add ./
```

```bash
claude plugin install marketing@marketing-tools --scope project
```

入れた後は、新しい会話を始めると次の2つのコマンドが使えます。

| コマンド | チーム | できること |
|---|---|---|
| `/marketing:sns-team [媒体] [テーマ]` | SNS投稿作成チーム（統括＋2人） | X・YouTube・ショート・Instagram・Threads・Substack・Facebook の投稿を作る |
| `/marketing:connect-team [やりたいこと]` | API・MCP接続チーム（統括＋2人） | 外部ツールを、安全装置を入れてから1つずつつなぐ |

コマンド名を打たずに「Xの投稿を作って」「Google ドライブをつなぎたい」と頼んでも、Claude が自動で選びます。

## 例
```
/marketing:sns-team x AIで日報を時短する方法
/marketing:sns-team substack この文字起こしを記事にして（続けて文字起こしを貼る）
/marketing:connect-team Google ドライブの資料をAIに読ませたい
```

## チームの中身
### SNS投稿作成チーム（`plugins/marketing/agents/sns-*.md`）
聞く → 作る → 確かめる → 直す → 仕上げ の順で進みます。
| 担当 | ファイル |
|---|---|
| 統括（調べる・題材の候補を★おすすめ付きで出す・企画・保存。投稿はしない） | `plugins/marketing/skills/sns-team/SKILL.md`（コマンドを動かすメインの会話） |
| 書き手 | `sns-writer.md` |
| 確かめ担当（機械チェック＋チェックシート） | `sns-checker.md` |

- 先に `knowledge/` に自分の情報を書いてください（`knowledge/README.md`）。
- できた物は `output/sns/<媒体>/<日付>_<種類>_<題>/` に `本文.md` と `確認結果.md` で保存されます。
- 機械チェックだけ試す: `python3 plugins/marketing/skills/sns-team/scripts/sns_check.py x output/sns/x/.../本文.md`

### API・MCP接続チーム（`plugins/marketing/agents/connect-*.md`）
| 担当 | ファイル |
|---|---|
| 統括（環境を調べる・承認後に安全装置を入れる・記録。キーの値は出さない） | `plugins/marketing/skills/connect-team/SKILL.md`（コマンドを動かすメインの会話） |
| 案内担当（公式ページで最新の手順を確認） | `connect-guide.md` |
| 確かめ担当（成功/失敗と件数だけ） | `connect-verifier.md` |

- 安全チェックだけ試す: `python3 plugins/marketing/skills/connect-team/scripts/env_check.py`

## 注意
- コマンドやエージェントは、Claude Code を起動した時に読み込まれます。追加・変更した後は新しい会話を始めてください。
- このチームは、講座ページで紹介されている「役割分担・手順・安全ルール」の考え方を参考に、独自に書いたものです。講座の配布物（スキルZIP）は含みません。
