---
name: commit-message
description: 產生符合團隊規範的 commit message。當使用者要 commit、要寫 commit message,或問這次改動要怎麼寫 commit 時使用。
---

# Commit Message 規範

格式:`<type>(<scope>): <subject>`

type 只能是:feat / fix / refactor / docs / test / chore
subject 用祈使句、不加句號、50 字以內

範例:
輸入:加了 JWT 登入
輸出:feat(auth): implement JWT-based authentication
