# AGENTS.md

このリポジトリで作業するエージェント向けのガイドラインです。

## 作業前に読むもの

あらゆるタスクを開始する前に、下記を必ず把握してください。
- `README.md`
- `.mise/tasks/`
- `Makefile`

## README の運用

- `README.md` と `README.ja.md` は、言語違いの完全なミラーとして維持してください。
- 対応箇所を見出しで追いやすくするため、`README.ja.md` の `#`, `##`, `###`, `####` などの見出しは `README.md` と同じ英語に必ず一致させてください。

## Task の運用

- すべての task は POSIX 互換の bash script です。`set -euo pipefail` を維持してください。
- 環境変数や command の検証には `require_env` / `require_command` ヘルパを使ってください。
- 副作用のある操作には `--dry-run` を、上書きを伴う操作には `--force` を用意してください。
- secret(age identity、`~/.config/age/keys.txt`)を log や標準出力に表示しないでください。

## Git の運用

- commit message は [Conventional Commits](https://www.conventionalcommits.org/) に従ってください。
- commit message は英語で書いてください。
