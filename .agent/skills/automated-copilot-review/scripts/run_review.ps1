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
