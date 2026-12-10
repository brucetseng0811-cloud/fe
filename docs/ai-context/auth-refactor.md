# Auth Refactor Context

## Goal
Refactor the auth middleware to support provider-based routing.

## Current decisions
- Keep existing JWT format for backward compatibility.
- Do not expose upstream provider tokens to frontend.
- Use centralized error format.

## Changed files
- src/middleware.ts
- src/lib/auth/session.ts
- src/app/api/auth/route.ts

## Open TODOs
- Add tests for expired token handling.
- Verify streaming endpoint still rejects invalid API keys.
- Run pnpm test:auth.

## Important constraints
- Never log user API keys.
- OpenAI-compatible error shape must be preserved.