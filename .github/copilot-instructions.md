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
