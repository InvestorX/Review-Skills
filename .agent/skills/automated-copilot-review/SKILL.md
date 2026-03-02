---
name: automated-copilot-review
description: >
  Generates an automated code review using GitHub Copilot CLI
  for any local uncommitted changes. The agent must trigger this
  skill immediately after writing or refactoring code, and before
  presenting the final Artifact to the user.
---

# Automated Code Review via GitHub Copilot CLI

## Objective
The objective of this skill is to automatically perform a multi-model, dual-agent code review using GitHub Copilot CLI on any local uncommitted changes. This reduces intermediate review fatigue for the user and ensures high code quality. 

## Prerequisites
Before executing the review, verify the following conditions using your available tools:

1. **Git repository check**: Run `git status` to confirm the workspace is a git repository.
   If it fails, skip this skill and notify the user that automated review requires a git repository.

2. **Copilot CLI availability**: Run `copilot --version` to verify the CLI is installed.
   If the command fails, skip this skill and inform the user to install GitHub Copilot CLI.

3. **Uncommitted changes check**: Run `git diff --stat` to verify there are actual changes to review.
   If no changes exist, skip the review and proceed normally.

## Trigger Conditions
- **Trigger**: Execute this skill automatically when you (the agent) have finished writing code, refactoring, or fixing a bug, AND before you present the final artifact or ask the user for approval. 
- **Do NOT Trigger**: If you only edited a document, tweaked configuration slightly, or just ran tests.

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

*(Note: Replace `<REVIEW_MODEL>` in the command below with the appropriate model name or remove the --model flag to use default).*

## Execution Steps

### Step 1: Verify Prerequisites
(Refer to the Prerequisites section above and verify them)

### Step 2: Prepare Output Directory
Ensure the output directory exists:
- Run: `mkdir -p .agent` (on macOS/Linux) or `New-Item -ItemType Directory -Force -Path .agent` (on Windows PowerShell)
- This directory will hold the temporary review output file.

### Step 3: Execute Review Command
Execute the following prompt using the Copilot CLI.

**macOS / Linux (Bash):**
```bash
copilot --agent=code-review \
  --prompt "Review the current uncommitted git changes in this repository. Focus exclusively on: 1) Security vulnerabilities (SQL injection, XSS, authentication bypasses, secrets exposure), 2) Critical logic bugs (null pointer dereferences, off-by-one errors, race conditions, infinite loops), 3) Performance degradations (N+1 queries, memory leaks, unnecessary O(n^2) operations), 4) Architectural anti-patterns that violate project conventions. Do NOT report style formatting, naming conventions, or minor suggestions. For each issue found, provide: severity (CRITICAL/HIGH/MEDIUM), file and line reference, and a clear explanation. If no critical or high issues are found, respond with exactly: NO_CRITICAL_ISSUES_FOUND" \
  --yolo \
  --model <REVIEW_MODEL> \
  > .agent/review_output.txt 2>&1
```

**Windows (PowerShell):**
```powershell
copilot --agent=code-review `
  --prompt "Review the current uncommitted git changes in this repository. Focus exclusively on: 1) Security vulnerabilities (SQL injection, XSS, authentication bypasses, secrets exposure), 2) Critical logic bugs (null pointer dereferences, off-by-one errors, race conditions, infinite loops), 3) Performance degradations (N+1 queries, memory leaks, unnecessary O(n^2) operations), 4) Architectural anti-patterns that violate project conventions. Do NOT report style formatting, naming conventions, or minor suggestions. For each issue found, provide: severity (CRITICAL/HIGH/MEDIUM), file and line reference, and a clear explanation. If no critical or high issues are found, respond with exactly: NO_CRITICAL_ISSUES_FOUND" `
  --yolo `
  --model <REVIEW_MODEL> `
  | Out-File -FilePath .agent\review_output.txt -Encoding utf8
```
*(Optionally you can use the script `.agent/skills/automated-copilot-review/scripts/run_review.ps1` if available).*

Wait maximum up to 60 seconds.

### Step 4: Read Review Feedback
Use your `view_file` tool to read the contents of `.agent/review_output.txt`.

**Important**: Do NOT attempt to read the terminal output directly using `read_terminal`.
Due to the Terminal Blindness issue in Antigravity, you MUST read the file
from the filesystem using view_file. Direct terminal output capture is unreliable.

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

If FAIL and `retry_count` < 3 (where `max_retries` is 3):
1. Interpret each identified issue from the Copilot CLI output.
2. For each CRITICAL or HIGH severity issue:
   a. Identify the affected file and line range.
   b. Apply the necessary code fix using your code editing tools.
   c. Increment an internal `total_issues_fixed` counter.
3. Increment your `retry_count`.
4. Return to Step 3 to re-run the Copilot CLI review on the updated code.

If `retry_count` >= 3:
1. Log a warning: "Maximum remediation attempts reached. Some issues may remain."
2. Include all unresolved issues in the final report for user attention.
3. Proceed to Step 6.

### Step 6: Generate Final Report
Include the following summary in your final Artifact or response to the user:

```markdown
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

## Error Handling
Follow these actions when encountering errors during this skill:
- **Git Repository Not Initialized**: (Detected by `git status` failing). Action: Skip skill and notify user "Gitリポジトリが必要です".
- **Copilot CLI Not Installed**: (Detected by `copilot --version` failing). Action: Skip skill and notify user "Copilot CLIをインストールしてください".
- **No Uncommitted Changes**: (Detected by `git diff --stat` returning empty). Action: Skip skill, proceed normally without notifying user.
- **CLI Execution Timeout**: (Process > 60s). Action: Kill process, continue to Step 6, log warning "レビュータイムアウト".
- **CLI Execution Error**: (Non-zero exit code). Action: Continue to Step 6, log warning "レビュー実行エラー".
- **Empty Output File**: (File size 0). Action: Continue to Step 6, log warning "レビュー結果取得失敗".
- **Output File Missing**: (`view_file` fails). Action: Continue to Step 6, log warning "出力ファイルなし".
- **Max Retries Reached**: (`retry_count >= 3`). Action: Continue to Step 6 with unresolved issues listed.
- **Authentication Failure**: (Auth error in output). Action: Skip skill and notify user "GitHub認証を確認してください".
- **Specified Model Unavailable**: (Model error or API error in CLI output). Action: Re-run without the `--model` flag. Log warning "指定モデル利用不可、デフォルトにフォールバック". 
