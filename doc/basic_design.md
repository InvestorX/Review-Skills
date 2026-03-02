# 基本設計書：自動コードレビュー Agent Skill

| 項目 | 内容 |
|------|------|
| ドキュメントID | BD-001 |
| バージョン | 1.0 |
| 作成日 | 2026-03-01 |
| 関連要件 | REQ-001 |
| ステータス | 初版作成 |

---

## 1. システム概要

### 1.1 アーキテクチャ概観

本システムは「**マルチモデル・デュアルエージェント構成**」を採用する。Antigravity エージェント（生成側：Gemini 3 Pro 等）がコードを生成した直後に、GitHub Copilot CLI の `code-review` エージェント（検証側：GPT-5.2-Codex 等）が差分を評価する。異なるアーキテクチャとプロンプト方針を持つ2つのAIモデルが相互監視することで、ハルシネーション（幻覚）を効果的に検出・排除する。

```mermaid
graph TB
    subgraph Antigravity["Google Antigravity"]
        A[ユーザー: タスク指示] --> B[Antigravity エージェント<br/>Gemini 3 Pro]
        B --> C{コード変更完了?}
        C -->|Yes| D[Agent Skill トリガー<br/>automated-copilot-review]
    end

    subgraph Skill["Agent Skill 実行フロー"]
        D --> E[run_command:<br/>Copilot CLI 実行]
        E --> F[出力リダイレクト<br/>.agent/review_output.txt]
        F --> G[view_file:<br/>レビュー結果読取]
        G --> H{クリティカル問題?}
        H -->|No| I[レビューPASS]
        H -->|Yes| J[自律修正]
        J --> K{リトライ上限?}
        K -->|No| E
        K -->|Yes| L[警告付きで続行]
    end

    subgraph Result["最終出力"]
        I --> M[レビューサマリー付き<br/>アーティファクト]
        L --> M
        M --> N[ユーザーへ提示<br/>最終レビューのみ]
    end

    style A fill:#ff6b9d,color:#fff
    style B fill:#00d4ff,color:#fff
    style D fill:#ff6b9d,color:#fff
    style E fill:#00d4ff,color:#fff
    style M fill:#ff6b9d,color:#fff
```

### 1.2 コンポーネント構成

本システムは以下のコンポーネントで構成される。

| コンポーネント | 責務 | 配置場所 |
|---------------|------|----------|
| **SKILL.md** | スキル定義・エージェント指示書 | `.agent/skills/automated-copilot-review/SKILL.md` |
| **copilot-instructions.md** | プロジェクト固有レビューコンテキスト | `.github/copilot-instructions.md` |
| **review_output.txt** | レビュー結果の一時保存 | `.agent/review_output.txt` |
| **Copilot CLI** | 外部レビューエージェント | ローカルインストール済み CLI |

---

## 2. データフロー設計

### 2.1 処理の全体フロー

```mermaid
sequenceDiagram
    participant U as ユーザー
    participant AG as Antigravity エージェント
    participant SK as Agent Skill
    participant CLI as Copilot CLI
    participant FS as ファイルシステム

    U->>AG: タスク指示
    AG->>AG: コード生成/変更
    AG->>SK: スキルトリガー（自動）
    
    loop 自己修復ループ（最大3回）
        SK->>CLI: run_command（非対話実行）
        CLI->>CLI: git diff 分析
        CLI->>FS: 結果出力（リダイレクト）
        SK->>FS: view_file で結果読取
        
        alt クリティカル問題あり
            SK->>AG: 自律修正指示
            AG->>AG: コード修正
        else 問題なし or 軽微のみ
            SK->>AG: レビューPASS
        end
    end
    
    AG->>U: レビューサマリー付きアーティファクト
```

### 2.2 入出力データ

#### 入力データ

| データ | ソース | 形式 | 説明 |
|--------|--------|------|------|
| コード差分 | Git ワーキングツリー | `git diff` 出力 | Copilot CLI が自動取得 |
| レビュープロンプト | SKILL.md | テキスト | レビュー観点の指示 |
| プロジェクトコンテキスト | copilot-instructions.md | Markdown | コーディング規約等 |

#### 出力データ

| データ | 出力先 | 形式 | 説明 |
|--------|--------|------|------|
| レビュー結果 | `.agent/review_output.txt` | Markdown テキスト | Copilot CLI の分析結果 |
| レビューサマリー | ユーザー向けアーティファクト | テキスト | 問題数・修正数のサマリー |

---

## 3. スキルのトリガー設計

### 3.1 プログレッシブ・ディスクロージャー

Antigravity はスキルのYAMLフロントマター（`name` と `description`）のみを事前にロードする。エージェントが現在のタスクコンテキストにおいてスキルが必要と判断した場合にのみ、SKILL.md の本文を展開する。

```
[エージェント起動]
  ↓
[スキル一覧のメタデータをロード]
  name: automated-copilot-review
  description: "...code review...uncommitted changes..."
  ↓
[コード変更タスク実行]
  ↓
[コード変更完了 → コンテキストマッチ → スキル本文を展開・実行]
```

### 3.2 トリガー条件の設計方針

| 条件 | 説明 |
|------|------|
| **肯定条件** | コード変更、リファクタリング、バグ修正の論理ブロックが完了したとき |
| **否定条件（実行しない）** | ドキュメント編集のみ、設定ファイルの微修正、テスト実行のみ |

---

## 4. Copilot CLI 実行設計

### 4.1 コマンド構成

```
copilot --agent=code-review \
        --prompt "<レビュープロンプト>" \
        --yolo \
        --model <指定モデル>
```

#### フラグの役割

| フラグ | 役割 | 必須/任意 |
|--------|------|-----------|
| `--agent=code-review` | コード分析特化サブエージェントへの直接委譲 | 必須 |
| `--prompt` | 非対話実行（単一プロンプト → 完了後自動終了） | 必須 |
| `--yolo` | 全承認プロンプトスキップ（完全自動実行） | 必須 |
| `--model` | レビュー用モデルの明示指定 | 任意 |

### 4.2 プロンプト設計

レビュープロンプトは以下の要素で構成される。

```
[分析対象の指定]
  → "current uncommitted git changes"

[レビュー観点]
  → セキュリティ脆弱性
  → ロジックバグ
  → パフォーマンス劣化
  → アーキテクチャ上のアンチパターン

[除外事項]
  → スタイル/フォーマットの指摘は除外

[出力形式]
  → Markdown 形式で明確に出力
```

### 4.3 OS別コマンド差異

| OS | リダイレクト構文 | 備考 |
|----|------------------|------|
| Windows (PowerShell) | `> .agent\review_output.txt` | `&&` は使用不可、`|` でパイプ |
| macOS / Linux (Bash) | `> .agent/review_output.txt` | 標準的なリダイレクト |

---

## 5. ターミナルブラインドネス回避設計

### 5.1 問題の本質

Antigravity のエージェントが `run_command` でターミナル実行した場合、VS Code のシェル統合エスケープシーケンス（`633;A` 等）が標準出力に混入する。これにより、エージェントはコマンド出力を「空」と認識し、処理が破綻する。

### 5.2 回避アーキテクチャ

```
[従来: 直接読取 → 失敗]
  run_command → stdout → エージェント（読取不能）

[回避策: ファイル経由]
  run_command → stdout → ファイルリダイレクト → ファイルシステム
                                                    ↓
                                          view_file → エージェント（読取成功）
```

### 5.3 一時ファイル管理

| 項目 | 設計 |
|------|------|
| ファイルパス | `.agent/review_output.txt`（ワークスペース相対） |
| ライフサイクル | レビュー実行時に上書き作成 → スキル完了後はそのまま保持（履歴参照用） |
| `.gitignore` への追加 | 推奨（レビュー出力はコミット対象外） |

---

## 6. 自己修復ループ設計

### 6.1 ループフロー

```mermaid
flowchart TD
    A[レビュー実行] --> B[結果読取]
    B --> C{結果判定}
    C -->|PASS: 問題なし| D[完了 → ユーザーへ報告]
    C -->|FAIL: クリティカル問題あり| E{リトライカウント < 3?}
    E -->|Yes| F[問題分析 → 自律修正]
    F --> G[リトライカウント++]
    G --> A
    E -->|No| H[警告付きで完了 → ユーザーへ報告]

    style D fill:#22c55e,color:#fff
    style H fill:#ef4444,color:#fff
```

### 6.2 結果判定ロジック

Copilot CLI のレビュー出力はLLMの自然言語出力であるため、厳密な構造化パースではなく**ファジーマッチング**で判定する。

| 判定 | 条件（キーワードマッチ） |
|------|--------------------------|
| **PASS** | "no critical issues", "no major issues", "looks good", "LGTM", "approved" 等 |
| **FAIL** | "security vulnerability", "critical bug", "SQL injection", "race condition", "memory leak" 等 |
| **WARN（軽微）** | 上記以外の指摘（スタイル提案等）→ レポートに含めるがループ不要 |

---

## 7. レポート設計

### 7.1 ユーザー向けサマリーフォーマット

最終アーティファクトに以下のセクションを付加する。

```markdown
---
## 🤖 自動コードレビュー結果

| 項目 | 結果 |
|------|------|
| レビューエンジン | GitHub Copilot CLI (code-review agent) |
| 検出された問題 | X 件 |
| 自律修正済み | Y 件 |
| 残存する軽微指摘 | Z 件 |

> Code has been automatically reviewed by Copilot CLI. 
> X issues were identified and Y were autonomously resolved.
---
```

---

## 8. セキュリティ設計

### 8.1 リスクと対策

| リスク | 影響 | 対策 |
|--------|------|------|
| `--yolo` によるファイルシステム全アクセス | ワークスペース外ファイルの読書き | Dev Container での隔離実行を推奨 |
| プロンプトインジェクション | 悪意あるコード内の指示によるCLI誤動作 | レビュースコープを `git diff` に限定するプロンプト設計 |
| 認証トークンの漏洩 | レビュー出力への機密情報混入 | `.agent/review_output.txt` を `.gitignore` に追加 |
| LLM の予期せぬ挙動 | ファイル破壊操作 | `--agent=code-review` でスコープをレビューに限定 |

### 8.2 Dev Container による隔離実行の具体的手順

> [!IMPORTANT]
> 2026-03-01 レビュー指摘に基づき追記。Dev Container 隔離実行の具体的なユーザー操作手順を追加。

`--yolo` フラグによる全権限自動承認のリスクを最小化するため、**Dev Container（開発コンテナ）** 内でスキルを実行することを推奨する。Dev Container とは、Docker コンテナ内に開発環境を構築し、ホストマシンのファイルシステムや環境から隔離された状態で作業する仕組みである。

#### ステップ1: 前提条件の準備

| 必要ツール | 用途 |
|-----------|------|
| **Docker Desktop** | コンテナランタイム（Windows / macOS で利用可能） |
| **Antigravity (VS Code ベース)** | Dev Containers 拡張機能が組み込み or インストール可能 |

#### ステップ2: devcontainer.json の作成

プロジェクトルートに `.devcontainer/devcontainer.json` を配置する。以下は本スキル用の推奨構成例である。

```json
{
  "name": "Secure Review Environment",
  "image": "mcr.microsoft.com/devcontainers/base:ubuntu",
  "features": {
    "ghcr.io/devcontainers/features/git:1": {},
    "ghcr.io/devcontainers/features/github-cli:1": {},
    "ghcr.io/devcontainers/features/node:1": {}
  },
  "postCreateCommand": "gh auth login && gh extension install github/gh-copilot",
  "customizations": {
    "vscode": {
      "settings": {
        "terminal.integrated.defaultProfile.linux": "bash"
      }
    }
  },
  "mounts": [],
  "remoteUser": "vscode"
}
```

##### 設定のポイント

| 設定項目 | 説明 | セキュリティ上の意味 |
|----------|------|---------------------|
| `image` | 軽量な Ubuntu ベースイメージを使用 | ホストOSから完全に分離された環境 |
| `features` | Git, GitHub CLI, Node.js を自動インストール | Copilot CLI の動作に必要な依存を包含 |
| `postCreateCommand` | コンテナ初回起動時に GitHub 認証と Copilot CLI をセットアップ | 認証情報はコンテナ内に閉じ込められる |
| `mounts: []` | 空配列＝追加マウントなし | ワークスペース以外のホストディレクトリへのアクセスを遮断 |
| `remoteUser` | 非rootユーザー（`vscode`）で実行 | root 特権によるシステム破壊を防止 |

#### ステップ3: Dev Container の起動と利用

```
1. Antigravity でプロジェクトを開く
   ↓
2. コマンドパレット（Ctrl+Shift+P）→「Dev Containers: Reopen in Container」
   ↓
3. Docker がコンテナをビルド＆起動（初回は数分かかる）
   ↓
4. コンテナ内でターミナルが開く → この環境が隔離された作業環境
   ↓
5. この状態で Agent Skill が実行する copilot --yolo は
   コンテナ内のファイルシステムにのみアクセス可能
   → ホストマシンのファイルは安全
```

#### 隔離によって得られる保護

| 脅威 | ホスト環境（隔離なし） | Dev Container（隔離あり） |
|------|----------------------|--------------------------|
| `--yolo` によるワークスペース外ファイルアクセス | ホスト全体がリスク対象 | コンテナ内のワークスペースに限定 |
| プロンプトインジェクションによる任意コマンド実行 | ホストOSに直接影響 | コンテナ内に閉じ込められる |
| 認証トークンの漏洩 | ホストの ~/.config 等にアクセス可能 | コンテナ固有の認証スコープに限定 |
| 悪意あるファイル操作 | ホストファイルシステムが破壊される | コンテナを破棄すれば復旧可能 |

> **補足**: Dev Container を使用しない場合でも、少なくともワークスペースディレクトリ外へのアクセス権限が制限されたユーザーアカウントでの実行を推奨する。

---

## 9. 将来拡張ポイント

| 拡張項目 | 概要 | 関連アプローチ |
|----------|------|----------------|
| VS Code tasks.json 統合 | ショートカットキーからの手動レビュートリガー | 実装アプローチ2 |
| Git pre-commit フック | コミット時の強制レビューゲート | 実装アプローチ3 |
| GitHub Actions 統合 | PR作成時のAgentic CI/CDレビュー | 実装アプローチ3 |
| MCP クロスプラットフォーム連携 | Antigravity↔Copilot間の構造的コンテキスト共有 | MCP統合 |
| リポジトリメモリ活用 | プロジェクト固有の学習に基づく精度向上 | Copilot CLI機能 |
