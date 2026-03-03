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
    [int]$TimeoutSeconds = 600,
    [string]$ReviewPrompt = "",
    [string]$Model = ""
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
}
catch {
    Write-Error "Git is not available"
    exit 3
}

try {
    copilot --version *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Copilot CLI is not available"
        exit 3
    }
}
catch {
    Write-Error "Copilot CLI is not installed"
    exit 3
}

# 出力ディレクトリ作成
$outputDir = Split-Path -Parent $OutputPath
if ($outputDir -and -not (Test-Path $outputDir)) {
    New-Item -ItemType Directory -Force -Path $outputDir | Out-Null
}

# Copilot CLI 実行（Jobを使用したタイムアウト制御）
# stderr はメイン出力に混入させず、別ファイル（.err）に直接リダイレクトする
$cwd = (Get-Location).Path
$errPath = "$OutputPath.err"
$job = Start-Job -ScriptBlock {
    param($Prompt, $ModelStr, $WorkingDirectory, $StderrPath)
    Set-Location -Path $WorkingDirectory
    $env:NO_COLOR = "1"
    # 外部コマンド（copilot）のUnicode出力を正しくキャプチャするためUTF-8に設定
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
    if ($ModelStr) {
        copilot -p $Prompt --yolo --model $ModelStr 2>$StderrPath
    }
    else {
        copilot -p $Prompt --yolo 2>$StderrPath
    }
} -ArgumentList $ReviewPrompt, $Model, $cwd, $errPath

try {
    if ($job | Wait-Job -Timeout $TimeoutSeconds) {
        # 完了した場合、stdout のみをメイン出力ファイルに保存
        $results = Receive-Job $job
        $results | Out-File -FilePath $OutputPath -Encoding utf8
        
        # 子ジョブのエラー状態を確認
        if ($job.JobStateInfo.State -eq 'Failed' -or ($job.ChildJobs.Count -gt 0 -and $job.ChildJobs[0].JobStateInfo.State -eq 'Failed')) {
            "REVIEW_ERROR: Job execution failed" | Out-File -FilePath "$OutputPath" -Append -Encoding utf8
            exit 2
        }
    }
    else {
        # タイムアウト
        Stop-Job $job
        "REVIEW_TIMEOUT: Process exceeded ${TimeoutSeconds}s limit" | Out-File -FilePath $OutputPath -Encoding utf8
        exit 1
    }
}
finally {
    Remove-Job $job -Force -ErrorAction SilentlyContinue
}

exit 0
