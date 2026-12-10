---
name: project-structure-onboarding
description: Generate a beginner-friendly project structure onboarding document for new team members. Use when the user asks for project structure docs, onboarding docs, newcomer guides, or an introduction to how the repository is organized.
---

# Project Structure Onboarding

Use this skill to create or update a simple newcomer-facing document that explains the repository structure.

## Goal

Produce a concise entry-level document that helps new developers understand:

- What this project is for
- Where important files and folders live
- How the main app flow is organized
- Where to start when making common changes
- Any project-specific conventions that matter for day one

## Workflow

1. Ask the user where to focus if the request is broad.
   - Example: 「你想先介紹整個專案，還是只介紹前端資料夾結構？」
   - If the user already provides a scope, proceed directly.
2. Inspect the relevant project files and folders.
   - Prefer reading `README`, package/config files, routing files, app entry files, and major source directories.
   - Do not document guesses; only describe what can be confirmed from the repo.
3. Create or update a newcomer document.
   - Default path: `docs/project-structure.md`, unless the user specifies another path.
   - Keep wording beginner-friendly and practical.
4. Include a short verification note in the final response describing what was inspected.

## Suggested Document Template

```markdown
# Project Structure Guide

這份文件給第一次加入專案的新人閱讀，幫助你快速理解專案怎麼組織、重要檔案在哪裡，以及修改功能時可以從哪裡開始。

## 專案概覽

- 專案用途：...
- 主要技術：...
- 啟動方式：...

## 目錄結構

```text
.
├── ...
```

## 重要資料夾與檔案

### `src/...`

說明這個資料夾負責什麼、常見會改哪些檔案。

## 常見修改情境

- 新增頁面：從 ... 開始
- 修改共用元件：看 ...
- 修改狀態管理：看 ...
- 修改 API 串接：看 ...

## 專案慣例

- 狀態管理：本專案共享狀態使用 Jotai。
- 命名、檔案放置或其他從專案確認到的規則：...

## 新人建議閱讀順序

1. ...
2. ...
3. ...
```

## Style Guidelines

- Write in Traditional Chinese unless the user asks for another language.
- Keep it short and practical; avoid exhaustive architecture documentation.
- Prefer bullets and small sections over long paragraphs.
- Include code paths with backticks.
- Do not expose hidden implementation details that are not useful for onboarding.
- Follow project instructions. In this project, shared app state should be documented as using Jotai, not React Context or other state libraries.
