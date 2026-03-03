# 詳細設計書：自動コードレビュー Agent Skill

| 項目 | 内容 |
|------|------|
| ドキュメントID | DD-001 |
| バージョン | 1.1 |
| 作成日 | 2026-03-01 |
| 更新日 | 2026-03-01 |
| 関連要件 | REQ-001 |
| 関連基本設計 | BD-001 |
| ステータス | レビュー指摘対応済 |

---

## 1. ファイル構成詳細

### 1.1 ディレクトリツリー

```
<ワークスペースルート>/
├── .agent/
│   └── skills/
│       └── automated-copilot-review/
│           ├── SKILL.md              # メインスキル定義ファイル
│           └── scripts/
│               └── run_review.ps1    # Windows用レビュー実行ヘルパースクリプト
├── .github/
│   └── copilot-instructions.md       # プロジェクト固有レビューコンテキスト
├── .gitignore                        # review_output.txt 除外設定を追記
└── .agent/
    └── review_output.txt             # レビュー結果一時ファイル（実行時生成）
```

### 1.2 各ファイルの責務

| ファイル | 責務 | 生成タイミング |
|----------|------|----------------|
| `SKILL.md` | エージェントへの指示書本体。YAMLフロントマター + Markdown | 初期セットアップ時に配置 |
| `run_review.ps1` | OS差異吸収・タイムアウト制御のヘルパー | 初期セットアップ時に配置 |
| `copilot-instructions.md` | Copilot CLI が自動検出するコンテキスト | ユーザーがプロジェクトに合わせてカスタマイズ |
| `review_output.txt` | Copilot CLI 出力の一時保存先 | レビュー実行ごとに上書き生成 |

---

## 2. SKILL.md 詳細設計

### 2.1 YAMLフロントマター

YAMLフロントマターはプログレッシブ・ディスクロージャーの発見キーとなるため、以下の要件を満たす必要がある。

```yaml
---
name: automated-copilot-review
description: >
  Generates an automated code review using GitHub Copilot CLI
  for any local uncommitted changes. The agent must trigger this
  skill immediately after writing or refactoring code, and before
  presenting the final Artifact to the user.
---
```

#### フロントマター設計方針

| 要素 | 設計方針 |
|------|----------|
| `name` | ケバブケース。エージェントが一意に識別できる記述的な名前 |
| `description` | 「いつ」「何を」「なぜ」を含む。code review, uncommitted changes, before presenting to user というキーワードを「必ず」含める |

### 2.2 スキル本文の構造

スキル本文は以下のセクションで構成される。各セクションの設計詳細を後述する。

```
# Automated Code Review via GitHub Copilot CLI
├── ## Objective（目的）
├── ## Prerequisites（前提条件チェック）
├── ## Trigger Conditions（トリガー条件）
├── ## Model Configuration（モデル選択設定）
├── ## Execution Steps（実行手順）
│   ├── Step 1: 前提条件の検証
│   ├── Step 2: 出力ディレクトリの準備
│   ├── Step 3: レビューコマンドの実行
│   ├── Step 4: レビュー結果の読取
│   ├── Step 5: 結果判定と自己修復
│   └── Step 6: 最終レポート生成
└── ## Error Handling（エラーハンドリング）
```

---

## 3. 各実行ステップの詳細設計

### 3.1 Step 1: 前提条件の検証

エージェントはスキル実行前に以下を検証する。

```markdown
### Step 1: Verify Prerequisites

Before executing the review, verify the following conditions using your available tools:

1. **Git repository check**: Run `git status` to confirm the workspace is a git repository.
   If it fails, skip this skill and notify the user that automated review requires a git repository.

2. **Copilot CLI availability**: Run `copilot --version` to verify the CLI is installed.
   If the command fails, skip this skill and inform the user to install GitHub Copilot CLI.

3. **Uncommitted changes check**: Run `git diff --stat` to verify there are actual changes to review.
   If no changes exist, skip the review and proceed normally.
```

#### 検証結果の分岐

| 検証項目 | 成功時 | 失敗時 |
|----------|--------|--------|
| Git リポジトリ | 次ステップへ | スキルスキップ＋ユーザー通知 |
| Copilot CLI | 次ステップへ | スキルスキップ＋インストール案内 |
| 差分の存在 | 次ステップへ | スキルスキップ（正常終了） |

### 3.2 Step 2: 出力ディレクトリの準備

```markdown
### Step 2: Prepare Output Directory

Ensure the output directory exists:
- Run: `mkdir -p .agent` (on macOS/Linux) or `New-Item -ItemType Directory -Force -Path .agent` (on Windows PowerShell)
- This directory will hold the temporary review output file.
```

### 3.3 Step 3: レビューコマンドの実行

#### 3.3.1 コマンドテンプレート

**macOS / Linux (Bash):**
```bash
copilot --agent=code-review \
  --prompt "Review the current uncommitted git changes in this repository. Focus exclusively on: 1) Security vulnerabilities (SQL injection, XSS, authentication bypasses, secrets exposure), 2) Critical logic bugs (null pointer dereferences, off-by-one errors, race conditions, infinite loops), 3) Performance degradations (N+1 queries, memory leaks, unnecessary O(n^2) operations), 4) Architectural anti-patterns that violate project conventions. Do NOT report style formatting, naming conventions, or minor suggestions. For each issue found, provide: severity (CRITICAL/HIGH/MEDIUM), file and line reference, and a clear explanation. If no critical or high issues are found, respond with exactly: NO_CRITICAL_ISSUES_FOUND" \
  --yolo \
  --model <REVIEW_MODEL> \
  > .agent/review_output.txt 2>&1
```

> [!NOTE]
> 2026-03-01 レビュー指摘に基づき追記。`--model <REVIEW_MODEL>` の部分は Model Configuration セクション（下記 §3.3.4）で定義されたモデル名に置換する。省略時は Copilot CLI のデフォルトモデルが使用される。

**Windows (PowerShell):**
```powershell
copilot --agent=code-review `
  --prompt "Review the current uncommitted git changes in this repository. Focus exclusively on: 1) Security vulnerabilities (SQL injection, XSS, authentication bypasses, secrets exposure), 2) Critical logic bugs (null pointer dereferences, off-by-one errors, race conditions, infinite loops), 3) Performance degradations (N+1 queries, memory leaks, unnecessary O(n^2) operations), 4) Architectural anti-patterns that violate project conventions. Do NOT report style formatting, naming conventions, or minor suggestions. For each issue found, provide: severity (CRITICAL/HIGH/MEDIUM), file and line reference, and a clear explanation. If no critical or high issues are found, respond with exactly: NO_CRITICAL_ISSUES_FOUND" `
  --yolo `
  | Out-File -FilePath .agent\review_output.txt -Encoding utf8
```

#### 3.3.2 プロンプトの構造分析

| セクション | 内容 | 目的 |
|------------|------|------|
| 対象指定 | "current uncommitted git changes" | Copilot CLI に分析スコープを明示 |
| 観点1 | セキュリティ脆弱性 | SQLi, XSS, 認証バイパス, シークレット露出 |
| 観点2 | クリティカルロジックバグ | NullRef, Off-by-one, 競合状態, 無限ループ |
| 観点3 | パフォーマンス劣化 | N+1, メモリリーク, O(n²) |
| 観点4 | アーキテクチャ違反 | プロジェクト規約違反のアンチパターン |
| 除外指定 | スタイル/フォーマット/命名 | 高S/N比の維持（ノイズ除去） |
| 出力形式 | severity, file, line, explanation | 構造的な出力の誘導 |
| パス判定キー | "NO_CRITICAL_ISSUES_FOUND" | ファジーマッチング用の固定文字列 |

#### 3.3.3 タイムアウト制御

| 項目 | 設計値 |
|------|--------|
| コマンド実行タイムアウト | 60秒 |
| タイムアウト時の挙動 | プロセス強制終了 → 「レビュータイムアウト」警告をレポートに記載 → レビューなしで続行 |

#### 3.3.4 モデル選択設計

> [!IMPORTANT]
> 2026-03-01 レビュー指摘に基づき追記。FR-007（モデル選択戦略）に対応する詳細設計を追加。

SKILL.md 内に Model Configuration セクションを設け、レビュー用モデルの選択ロジックを定義する。

```markdown
## Model Configuration

The review model can be configured for different use cases:

**Default**: If no specific model is required, omit the `--model` flag entirely.
Copilot CLI will use its default model, which provides a balanced trade-off
between accuracy, speed, and cost.

**Explicit model selection**: When higher accuracy or specific capabilities are needed,
add the `--model` flag to the review command:
- For security-critical reviews: `--model gpt-5.2-codex`
- For fast feedback: `--model claude-3.5-sonnet`

**Model fallback**: If the specified model is unavailable (API error, rate limit, etc.),
re-execute the review command WITHOUT the `--model` flag to fall back to the default model.
Log a warning: "Specified model unavailable, falling back to default."
```

##### モデル選択の判断フロー

```
[SKILL.md 内のモデル設定を確認]
  ↓
[モデル指定あり?]
  ├─ Yes → --model <指定モデル> で実行
  │         ├─ 成功 → 次ステップへ
  │         └─ 失敗（APIエラー/レート制限） → --model なしで再実行
  └─ No → --model フラグなしで実行（デフォルト）
```

##### モデル選択の考慮事項

| 考慮事項 | 詳細 |
|----------|------|
| **推論精度 vs 速度** | 高精度モデルは検出精度が高いが応答時間が長い。60秒タイムアウトとの兼ね合いで選択 |
| **コスト** | モデルによりトークン単価が異なる。大規模差分の頻繁なレビューでは低コストモデルを推奨 |
| **コンテキストウィンドウ** | 大規模差分のレビューにはコンテキストウィンドウの大きいモデルが必要 |
| **マルチモデル相互監視** | 生成側（Gemini系）と異なるモデルファミリーをレビュー側で使用し、ハルシネーションの相互検出を最大化 |
| **ライセンスプラン** | GitHub Copilot のライセンスにより利用可能なモデルが異なる場合がある |

### 3.4 Step 4: レビュー結果の読取

```markdown
### Step 4: Read Review Feedback

Use your `view_file` tool to read the contents of `.agent/review_output.txt`.

**Important**: Do NOT attempt to read the terminal output directly.
Due to the Terminal Blindness issue in Antigravity, you MUST read the file
from the filesystem using view_file. Direct terminal output capture is unreliable.
```

#### エラーハンドリング

| 状態 | 対応 |
|------|------|
| ファイルが空 | Copilot CLI がサイレントに失敗した可能性 → 警告レポート＋続行 |
| ファイルが存在しない | リダイレクト失敗 → 警告レポート＋続行 |
| ファイル内容が正常 | 次ステップ（結果判定）へ |

### 3.5 Step 5: 結果判定と自己修復

#### 3.5.1 判定ロジック

```markdown
### Step 5: Analyze Results and Auto-Remediate

Analyze the review output and categorize the result:

**PASS Condition** (proceed to Step 6):
- Output contains "NO_CRITICAL_ISSUES_FOUND"
- OR output contains phrases like "no critical issues", "no major problems",
  "looks good", "LGTM", "code appears safe"

**FAIL Condition** (enter remediation loop):
- Output identifies issues with severity CRITICAL or HIGH
- OR output describes security vulnerabilities, logic bugs, or performance issues

**WARN Condition** (proceed to Step 6 with notes):
- Output contains only MEDIUM severity items or minor suggestions
```

#### 3.5.2 自己修復ループの制御変数

| 変数 | 初期値 | 説明 |
|------|--------|------|
| `retry_count` | 0 | 現在のリトライ回数 |
| `max_retries` | 3 | 最大リトライ回数 |
| `total_issues_found` | 0 | 検出された問題の累計 |
| `total_issues_fixed` | 0 | 修正された問題の累計 |

#### 3.5.3 自己修復手順

```markdown
**If FAIL and retry_count < max_retries:**

1. Interpret each identified issue from the Copilot CLI output.
2. For each CRITICAL or HIGH severity issue:
   a. Identify the affected file and line range.
   b. Apply the necessary code fix using your code editing tools.
   c. Increment `total_issues_fixed`.
3. Increment `retry_count`.
4. Return to Step 3 to re-run the Copilot CLI review on the updated code.

**If retry_count >= max_retries:**

1. Log a warning: "Maximum remediation attempts reached. Some issues may remain."
2. Include all unresolved issues in the final report for user attention.
3. Proceed to Step 6.
```

### 3.6 Step 6: 最終レポート生成

```markdown
### Step 6: Generate Final Report

Include the following summary in your final Artifact or response to the user:

```
## 🤖 Automated Code Review Summary

| Item | Result |
|------|--------|
| Review Engine | GitHub Copilot CLI (code-review agent) |
| Issues Detected | {total_issues_found} |
| Auto-Resolved | {total_issues_fixed} |
| Remaining Notes | {remaining_count} |
| Review Iterations | {retry_count + 1} |

> ✅ Code has been automatically reviewed by Copilot CLI.
> {total_issues_found} issues were identified and {total_issues_fixed}
> were autonomously resolved.
```

If there are remaining unresolved items, list them as actionable items for the user.
```

---

## 4. ヘルパースクリプト詳細設計

### 4.1 `run_review.ps1`（Windows PowerShell 用）

このスクリプトはOS差異を吸収し、タイムアウト制御を提供する。

```powershell
<#
.SYNOPSIS
    GitHub Copilot CLI を用いた自動コードレビュー実行スクリプト

.DESCRIPTION
    Copilot CLI の code-review エージェントを非対話モードで実行し、
    結果をファイルに出力する。タイムアウト制御を含む。

.PARAMETER OutputPath
    レビュー結果の出力先ファイルパス

.PARAMETER TimeoutSeconds
    コマンド実行のタイムアウト秒数

.PARAMETER ReviewPrompt
    レビュー時のカスタムプロンプト（省略時はデフォルト使用）

.OUTPUTS
    レビュー結果を指定されたファイルに出力。
    終了コード: 0=成功, 1=タイムアウト, 2=CLIエラー, 3=前提条件エラー
#>
param(
    [string]$OutputPath = ".agent\review_output.txt",
    [int]$TimeoutSeconds = 60,
    [string]$ReviewPrompt = ""
)

# デフォルトプロンプト
if (-not $ReviewPrompt) {
    $ReviewPrompt = @"
Review the current uncommitted git changes in this repository.
Focus exclusively on:
1) Security vulnerabilities
2) Critical logic bugs
3) Performance degradations
4) Architectural anti-patterns
Do NOT report style or formatting issues.
If no critical issues found, respond with: NO_CRITICAL_ISSUES_FOUND
"@
}

# 前提条件チェック
try {
    git status *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Not a git repository"
        exit 3
    }
} catch {
    Write-Error "Git is not available"
    exit 3
}

try {
    copilot --version *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Copilot CLI is not available"
        exit 3
    }
} catch {
    Write-Error "Copilot CLI is not installed"
    exit 3
}

# 出力ディレクトリ作成
$outputDir = Split-Path -Parent $OutputPath
if ($outputDir -and -not (Test-Path $outputDir)) {
    New-Item -ItemType Directory -Force -Path $outputDir | Out-Null
}

# Copilot CLI 実行（タイムアウト付き）
$process = Start-Process -FilePath "copilot" `
    -ArgumentList "--agent=code-review", "--prompt", "`"$ReviewPrompt`"", "--yolo" `
    -RedirectStandardOutput $OutputPath `
    -RedirectStandardError "$OutputPath.err" `
    -NoNewWindow `
    -PassThru

if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
    $process.Kill()
    "REVIEW_TIMEOUT: Process exceeded ${TimeoutSeconds}s limit" | Out-File -FilePath $OutputPath -Encoding utf8
    exit 1
}

if ($process.ExitCode -ne 0) {
    $errContent = Get-Content "$OutputPath.err" -Raw -ErrorAction SilentlyContinue
    "REVIEW_ERROR: Copilot CLI exited with code $($process.ExitCode)`n$errContent" | Out-File -FilePath $OutputPath -Encoding utf8
    exit 2
}

# エラーファイルのクリーンアップ
Remove-Item "$OutputPath.err" -ErrorAction SilentlyContinue

exit 0
```

---

## 5. copilot-instructions.md テンプレート設計

### 5.1 テンプレート構成

```markdown
# Project Review Guidelines for Copilot CLI

## Architecture Overview
<!-- プロジェクトのアーキテクチャ概要を記述 -->
This project follows [architecture pattern] with [key technologies].

## Coding Conventions
<!-- プロジェクト固有のコーディング規約 -->
- All methods must include @param/@return/@throws JSDoc tags
- Use camelCase for variables and functions
- Use PascalCase for classes and interfaces

## Security Requirements
<!-- セキュリティに関する必須事項 -->
- All user input must be sanitized before database queries
- Authentication tokens must never be logged or exposed

## Known Anti-Patterns to Flag
<!-- プロジェクト固有のアンチパターン -->
- Direct database queries without using the ORM layer
- Synchronous file I/O in request handlers

## Testing Requirements
<!-- テストに関する要件 -->
- All public methods must have corresponding unit tests
- Integration tests required for API endpoints
```

### 5.2 ファイル配置と自動検出

Copilot CLI は以下の順序でコンテキストファイルを検索する。

1. `<リポジトリルート>/.github/copilot-instructions.md`
2. `<リポジトリルート>/copilot-instructions.md`

存在する場合、プロンプトに自動結合される。

---

## 6. .gitignore 追加エントリ

```gitignore
# Automated review output (generated by Agent Skill)
.agent/review_output.txt
.agent/review_output.txt.err
```

---

## 7. エラーハンドリング設計一覧

| エラーケース | 検出方法 | 対処 | ユーザー通知 |
|-------------|----------|------|-------------|
| Git未初期化 | `git status` 失敗 | スキルスキップ | 「Gitリポジトリが必要です」 |
| Copilot CLI未インストール | `copilot --version` 失敗 | スキルスキップ | 「Copilot CLIをインストールしてください」 |
| 差分なし | `git diff --stat` 空出力 | スキルスキップ（正常） | 通知なし |
| CLI実行タイムアウト | プロセス60秒超過 | 強制終了 → 続行 | 「レビュータイムアウト」警告 |
| CLI実行エラー | 非ゼロ終了コード | 続行 | 「レビュー実行エラー」警告 |
| 出力ファイル空 | ファイルサイズ0 | 続行 | 「レビュー結果取得失敗」警告 |
| 出力ファイル不存在 | `view_file` 失敗 | 続行 | 「出力ファイルなし」警告 |
| 最大リトライ到達 | retry_count >= 3 | 未解決問題付きで続行 | 未解決問題リストを提示 |
| 認証失敗 | CLI出力に認証エラー | スキルスキップ | 「GitHub認証を確認してください」 |
| 指定モデル利用不可 | CLI出力にモデルエラー or APIエラー | `--model` フラグなしで再実行 | 「指定モデル利用不可、デフォルトにフォールバック」警告 |

---

## 8. テスト設計

### 8.1 テストシナリオ

| # | シナリオ | 入力条件 | 期待結果 |
|---|---------|----------|----------|
| T-01 | 正常パス（問題なし） | クリーンなコード変更 | PASS判定、サマリー付きアーティファクト |
| T-02 | 正常パス（問題あり→修正成功） | セキュリティ問題を含むコード | FAIL→修正→再レビューPASS |
| T-03 | 最大リトライ到達 | 修正困難な問題 | 3回ループ後に警告付き完了 |
| T-04 | Copilot CLI未インストール | CLI不在環境 | スキルスキップ＋通知 |
| T-05 | Git未初期化 | 非Gitディレクトリ | スキルスキップ＋通知 |
| T-06 | 差分なし | 全ファイルコミット済み | スキルスキップ（正常） |
| T-07 | タイムアウト | 大規模差分でCLI応答遅延 | タイムアウト警告＋続行 |
| T-08 | ターミナルブラインドネス | VS Codeエスケープシーケンス混入 | ファイル経由で正常読取 |
| T-09 | Windows環境実行 | PowerShell環境 | リダイレクト正常動作 |
| T-10 | copilot-instructions.md あり | コンテキストファイル配置済み | プロジェクト固有の指摘を含む |
| T-11 | モデル選択 | 複数モデルでレビュー実行 | 指定モデルで正常レビュー完了 |
| T-12 | モデルフォールバック | 無効モデル指定 | デフォルトモデルにフォールバック＋警告 |

---

## 2026-03-03: 追記・改訂（非推奨モデルの更新）

ユーザーからの指示により、旧バージョンのモデル名に基づく記述を以下の通りアップデートする。

**更新対象:**
- **§3.3.4 モデル選択設定**:
  - 変更前: 高速フィードバックの推奨例 `--model claude-3.5-sonnet`
  - 変更後: 今後は最新モデル `--model claude-sonnet-4.6` を指定するものとする

- **§3.3.3 タイムアウト制御 / §7 エラーハンドリング / §4.1 `run_review.ps1`**:
  - 変更前: コマンド実行のタイムアウト 60秒
  - 変更後: コマンド実行のタイムアウトを 600秒（10分） に設定（`60` → `600`）

---

## 2026-03-03: 追記・改訂（stderr ノイズ除去設計）

`run_review.ps1` の ScriptBlock 内で使用していた `2>&1` による stderr マージが、PowerShell の `ErrorRecord` として出力ファイルに混入する問題に対処。

**更新対象:**
- **§4.1 `run_review.ps1` の ScriptBlock**:
  - 変更前: `copilot ... 2>&1` で stderr を stdout にマージ
  - 変更後: `copilot ... 2>$StderrPath` で stderr を `.agent/review_output.txt.err` に直接リダイレクト。`Receive-Job` は stdout のみを受け取る

- **§4.1 `run_review.ps1` の ScriptBlock 内エンコーディング**:
  - 変更前: デフォルトのコンソールエンコーディング（CP932）により Unicode 文字が化ける
  - 変更後: `[Console]::OutputEncoding` と `$OutputEncoding` を UTF-8 に設定し、外部コマンド出力を正しくキャプチャ
