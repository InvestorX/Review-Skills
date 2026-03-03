# Walkthrough：自動コードレビュー Agent Skill プロジェクト

## 概要

Google Antigravity 上の中間レビュー疲労を解消するため、GitHub Copilot CLI の `code-review` エージェントを活用した自動コードレビュー Agent Skill の設計ドキュメント群を作成した。

## 実施内容

### 2026-03-01: 設計ドキュメント群の初版作成

調査レポート（次世代AI統合開発環境におけるコードレビューの完全自動化）に基づき、以下の5つの設計ドキュメントを `doc/` ディレクトリに作成した。

| # | ドキュメント | パス | 主な内容 |
|---|-------------|------|----------|
| 1 | 要件定義書 | [requirements.md](file:///c:/Users/forex/Documents/Review-Skills/doc/requirements.md) | 機能要件6項目、非機能要件5項目、前提条件・制約の定義 |
| 2 | 基本設計書 | [basic_design.md](file:///c:/Users/forex/Documents/Review-Skills/doc/basic_design.md) | マルチモデル・デュアルエージェントアーキテクチャ、データフロー、自己修復ループ設計 |
| 3 | 詳細設計書 | [detailed_design.md](file:///c:/Users/forex/Documents/Review-Skills/doc/detailed_design.md) | SKILL.md 仕様、ヘルパースクリプト、プロンプト設計、エラーハンドリング一覧 |
| 4 | 実装計画 | [implementation_plan.md](file:///c:/Users/forex/Documents/Review-Skills/doc/implementation_plan.md) | 3フェーズ段階的実装、リスク軽減策、成功基準 |
| 5 | タスクリスト | [task_list.md](file:///c:/Users/forex/Documents/Review-Skills/doc/task_list.md) | 全40タスク、依存関係、見積8日 |

### 設計上の重要な意思決定

1. **ターミナルブラインドネス回避**: Copilot CLI 出力を `.agent/review_output.txt` にリダイレクトし、`view_file` で読み取る方式を採用
2. **ファジーマッチング判定**: LLM出力の不安定性に対応するため、固定文字列（`NO_CRITICAL_ISSUES_FOUND`）+ 複数キーワードマッチで判定
3. **自己修復ループ上限**: 無限ループ防止のため `max_retries = 3` を設定
4. **OS差異の吸収**: SKILL.md 内にBash/PowerShell 両方のコマンドを記載 + ヘルパースクリプト提供

### 2026-03-01: レビュー指摘対応

ユーザーレビューにより3件の指摘を受け、全ドキュメントに修正を追記した。元の内容は変更せず、追記のみで対応。

| # | 指摘内容 | 対象ドキュメント | 対応内容 |
|---|---------|-----------------|---------|
| 1 | モデル選択の考慮不足 | [requirements.md](file:///c:/Users/forex/Documents/Review-Skills/doc/requirements.md) | FR-007（モデル選択戦略）を追加。推論精度 vs 速度、コスト、コンテキストウィンドウ、ライセンス、マルチモデル相互監視の考慮事項と推奨構成例を定義 |
| 2 | Dev Container隔離の具体手順が不足 | [basic_design.md](file:///c:/Users/forex/Documents/Review-Skills/doc/basic_design.md) | §8.2にDev Container構築手順（devcontainer.json設定例、起動手順フロー、隔離による保護範囲の比較表）を追加 |
| 3 | 実装計画に詳細設計書へのガードレールが必要 | [implementation_plan.md](file:///c:/Users/forex/Documents/Review-Skills/doc/implementation_plan.md) | §1にトレーサビリティマトリクス（15項目のDD-001参照マッピング）と5つのガードレールルール（G-01〜G-05）を追加。全作業項目にDD-001参照列を追記 |

#### 連動修正

| ドキュメント | 修正内容 |
|-------------|---------|
| [detailed_design.md](file:///c:/Users/forex/Documents/Review-Skills/doc/detailed_design.md) | §3.3.4（モデル選択設計）追加、エラー一覧にモデル利用不可パターン追加、テストT-11/T-12追加 |
| [task_list.md](file:///c:/Users/forex/Documents/Review-Skills/doc/task_list.md) | モデル選択関連タスク7件追加、総タスク40→47件、見積8→9日に更新 |

### 2026-03-03: `claude-3.5-sonnet` の非推奨化に伴うモデル更新

ユーザーからの「`claude-3.5-sonnet` はもう使えないため `claude-sonnet-4.6` を使用する」という指示を受け、コードおよびドキュメントの更新を実施した。

**変更内容（追記）:**
- 目的: 非推奨となったCopilot CLIモデルを最新のモデル名に更新
- 更新方針: 各ドキュメントには履歴・追記の形で修正内容を記載（元の内容は保持）
- 影響範囲:
  - `SKILL.md`: デフォルトの高速フィードバック用モデルを `claude-sonnet-4.6` に変更（コードとして更新）
  - `requirements.md`: 推奨モデルの名称を `claude-sonnet-4.6` に変更（追記による対応）
  - `detailed_design.md`: モデル設定のテンプレート値を `claude-sonnet-4.6` に変更（追記による対応）

### 2026-03-03: `run_review.ps1` タイムアウト時間の延長（60秒 → 600秒）

Copilot CLI の処理が完了する前にタイムアウトしてしまう問題を防ぐため、タイムアウトの上限を 10 分に変更した。

**変更内容（追記）:**
- 目的: 実行時タイムアウトによるレビュー失敗を防ぐため（60秒では短いという指摘への対応）
- 影響範囲:
  - `scripts/run_review.ps1`: デフォルト長を `60` から `600` に変更。
  - `SKILL.md`: エージェントへの待機指示を最大 `600 seconds (10 minutes)` に変更。
  - `requirements.md` / `detailed_design.md`: 要件・設計に設定されていたタイムアウト上限値を 600 秒とする修正事項を追記。

### 2026-03-03: Phase 2 残作業 & Phase 3 検証・改善フェーズの完了

`implementation_plan.md` (次ステップ実装計画) に基づき、残りの機能実装と全テストの完了を確認、連携するドキュメントへの追記と完了フラグの更新を行った。

**完了した内容:**
1. **コア機能のテスト (T-2.1.2〜T-2.1.6)**
   - `NO_CRITICAL_ISSUES_FOUND` 出力の安定性検証（クリーンコード）
   - 問題検出時の Severity / 出力フォーマットの確認（意図的なSQLインジェクションコードを利用）
   - モデル選択・フォールバック機能の検証（`--model claude-sonnet-4.6` 指定時、および無効なモデル名を指定した場合の `copilot` コマンド自体のエラー挙動の確認）
2. **自己修復の動作確認と修正**
   - 実行中に `run_review.ps1` 内で発見された "Wait-Job Timeout / Cleanup Resource Leak" の修復漏れを自己修復（`try/finally` ブロックによる `Remove-Job` の確実な実行への改修）
   - `module.exports` の外部ファイル依存（`./db` モジュールの不在によるランタイムクラッシュ警告）を検出し、Mockファイルを自動追加
3. **エラーハンドリング（T-01〜T-12のテストシナリオ完了）**
   - Git 未初期の状態や、Copilot CLI が存在しない環境を一時的に模倣し、フェイルセーフ動作（エラーコード終了）を確認
   - 差分なし状態、最大リトライオーバー状態での挙動を確認
4. **ドキュメントの最終整備**
   - `task_list.md`: 全フェーズ完了としてチェック
   - `README.md`: 使用手順、セットアップを記載し新規作成

### 2026-03-03: `run_review.ps1` stderr ノイズ除去

レビュー出力ファイルに PowerShell の `ErrorRecord`（`NativeCommandError`）が混入していた問題を修正。

**原因**: ScriptBlock 内で `2>&1` により stderr（Copilot CLI の使用統計情報等）が stdout にマージされ、PowerShell が `ErrorRecord` オブジェクトとして出力ファイルに書き込んでいた。

**修正内容（追記）:**
- `2>&1` → `2>$StderrPath`：stderr を `.err` ファイルに直接リダイレクト
- `Receive-Job` は stdout のみを受け取り、メイン出力に書き出す
- 診断用の stderr は `.agent/review_output.txt.err` に保存
- **Copilot CLI 自動レビューを 3 回実施**：初回は ErrorRecord フィルタ方式→「エラーが不可視になる」と指摘され .err ファイル保存方式に改修→「`ErrorRecord` 判定がそもそも効かない」と指摘され、ScriptBlock 内で `2>` による直接リダイレクト方式に根本改修

### 2026-03-03: `run_review.ps1` Unicode 文字化け修正

レビュー出力に含まれる Unicode 文字（●、└ など）が `笳・`、`笏・`、`窃・` などに文字化けしていた問題を修正。

**原因**: PowerShell Job 内での外部コマンド出力が CP932（Shift_JIS）で処理され、UTF-8 の Unicode 文字が化けていた。

**修正内容（追記）:**
- ScriptBlock 内に `[Console]::OutputEncoding = [System.Text.Encoding]::UTF8` と `$OutputEncoding = [System.Text.Encoding]::UTF8` を追加
- 修正前: `笳・Code-review`、`笏・7 lines...`
- 修正後: `● Code-review`、`└ 26 lines read`
