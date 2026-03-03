# Automated Copilot Review Skill

## プロジェクト概要

このプロジェクトは、Google Antigravity と GitHub Copilot CLI (`code-review` エージェント) を組み合わせ、**完全自動のコードレビューパイプライン**を確立するための Agent Skill です。

Antigravityエージェントがコードの変更を行った直後に自動でレビューを発動させ、セキュリティやロジックなどの問題があれば自己修復ループ（最大3回まで）を回して修正を試みます。

## セットアップ手順

1. **GitHub Copilot CLIのインストール**
   GitHub CLI と Copilot 拡張機能が必要です。
   ```bash
   gh auth login
   gh extension install github/gh-copilot
   ```
2. **本スキルの配置**
   リポジトリの `.agent/skills/automated-copilot-review` に `SKILL.md` と `scripts/run_review.ps1` が配置されていることを確認してください。
3. **Gitリポジトリの初期化**
   このスキルはGitの差分を元にレビューを行うため、実行ディレクトリは必ずGitリポジトリである必要があります。
   ```bash
   git init
   ```

## 使用方法

### Antigravity エージェントによる自動トリガー
基本的にはユーザーが手動で実行する必要はありません。Antigravityでコーディングの指示をした後、エージェントが修正を完了したタイミングで自動的にトリガーされます。

### 手動実行（スクリプト）
意図的にテストしたい場合は、同梱のPowerShellスクリプトを使用できます：
```powershell
powershell -ExecutionPolicy ByPass -File .\.agent\skills\automated-copilot-review\scripts\run_review.ps1
```
出力結果は `.agent/review_output.txt` に保存されます。

## トラブルシューティング

* **"Git is not available" / "Not a git repository"**: 
  カレントディレクトリがGitリポジトリではありません。`git init` を実行してください。
* **"Copilot CLI is not installed"**: 
  Copilot CLIがパスに通っていません。インストール状況を確認してください。
* **レビューがタイムアウトする**: 
  差分が大きすぎるか、回線状況が悪い可能性があります。デフォルトのタイムアウトは600秒（10分）に設定されています。
* **"REVIEW_ERROR: Job execution failed"**: 
  内部でCopilot CLIがクラッシュしています。認証切れ（`gh auth status`）などの原因が考えられます。