# CLAUDE.md — Engineering Rules (Company-Grade)

> **Read this file in full before writing or modifying any code in this repo.**
> These rules are binding. If you believe a rule should be broken for a specific case, STOP and ask the user for an explicit override using the syntax at the bottom of this file.
>
> **Note for this repo:** the rules below are written with a Node/TypeScript stack in mind, but the spirit applies universally. Where the text says "Express," read "your web framework." Where it says "Zod," read "your validation library (e.g., pydantic for Python)." The non-negotiables in §0 are stack-agnostic.

---

## 0. Non-negotiables (the "never let this ship" list)

These rules are absolute. Violating any of them is a bug, regardless of whether tests pass or the feature works on the happy path.

1. **Every HTTP route is authenticated by default.** Public routes must be explicitly whitelisted in code with a comment explaining why.
2. **Every route that accepts input validates that input server-side.** Client-side checks do not count. The server is the gatekeeper.
3. **Secrets never live in source code or in the repo.** They live in environment variables, and `.env` is gitignored.
4. **Payment, billing, secrets, and admin routes get an extra role/permission check on top of authentication.**
5. **Error paths are implemented, not TODO'd.** Every route handles: missing auth, bad input, not-found, conflict, and internal error.
6. **No committing to `main` directly.** Every change goes through a feature branch and a pull request, even for solo work.
7. **If I (Claude) am uncertain about a security-relevant decision, I stop and ask.** Paranoia beats a breach.

---

## 1. Project shape and structure

### 1.1 Frontend

- Do not write large single-file HTML apps with inline `<script>` blocks. If the app has more than ~3 screens or ~200 lines of JS, it needs a component-based structure.
- Default framework choice for new projects: React + Vite + TypeScript.
- Components live in their own files. No 500-line files.
- CSS: Tailwind for new projects unless told otherwise.

### 1.2 Backend

- Default stack for new projects: Node + Express + TypeScript + Zod + Prisma + Postgres. (For this repo, the actual stack may differ — apply the same separation of concerns.)
- Folder layout: routes (thin) → services (business logic) → db. Schemas live in their own folder. Middleware in its own folder.
- Routes are thin. Business logic lives in services.

### 1.3 Repo layout

- Root `README.md` is required (see §5).
- Root `.env.example` is required and lists every env var with a one-line description.
- `.gitignore` excludes: dependency folders, `.env`, `.env.*` (except `.env.example`), build outputs, `.DS_Store`, IDE folders.

---

## 2. Authentication and authorization

### 2.1 The default is "locked"

Every route is private until proven public. Apply auth middleware globally and explicitly mark public routes with a comment explaining why.

### 2.2 Roles and permissions

- Auth proves *who* the caller is. It does not prove *what they are allowed to do*.
- Admin-only routes (settings, billing config, user management) get an additional role check.
- Routes that act on user-owned data check ownership in the service.

### 2.3 Stripe and payment integrations

- Secret keys read from env vars only. Never logged, never returned in responses, never stored plaintext.
- Webhook endpoints verify the signature on every request.
- Routes that read or write payment config require auth + admin role.

### 2.4 JWTs and sessions

- JWT secret is a long random string from env. Tokens have short expiry (≤ 1 hour). Use refresh tokens for longer sessions.
- Never put sensitive data in a JWT payload — it's readable by anyone who has the token.

### 2.5 Passwords

- Hash with bcrypt (cost ≥ 12) or argon2id. Never md5, sha1, sha256, or homebrew hashing.
- Password minimum length: 12. No composition rules (per NIST).
- Never log or email passwords. Reset flows use time-limited single-use tokens.

---

## 3. Input validation

### 3.1 Server-side is the only validation that matters

- Every API route that accepts input defines a schema for body / query / params.
- Validate at the top of the handler or via middleware. On failure: respond 400 with a structured error.

### 3.2 Rules of thumb

- Strings: always min and max bounds.
- Numbers: always min and max bounds.
- IDs: validate format (UUID, cuid, numeric).
- Enums: use a fixed set, never free text.
- Dates: parse and validate.
- Money: integer cents, never floats.
- Unknown fields: strip by default; for admin inputs, reject.

### 3.3 Output validation

- For responses, explicitly select the fields you return. Never return raw user objects with passwordHash, stripeCustomerId, etc.

---

## 4. Error handling and "unhappy paths"

### 4.1 Standard failure modes (every route)

1. Missing or invalid auth → 401
2. Authenticated but not authorized → 403
3. Malformed input → 400
4. Resource not found → 404
5. Conflict → 409
6. Upstream failure → 502/503
7. Unhandled exception → 500 via a centralized handler that does not leak stack traces in production

### 4.2 Central error handler

- Logs full error server-side with request id, user id, route. Returns sanitized JSON to client.

### 4.3 The "try to break it yourself" rule

Before declaring an endpoint done, ask: what happens if the user sends no body? Extra fields? Wrong types? A 10MB payload? Isn't logged in? Is logged in but isn't the owner? The DB is down? The request is sent 100 times in a second?

If any of those produces a 500, a stack trace, or unintended behavior, the endpoint is not done.

---

## 5. Documentation

### 5.1 Root `README.md` must contain

1. What this project is (1-2 sentences).
2. Tech stack (one line).
3. Quick start: exact commands from `git clone` to running app.
4. Environment variables (point at `.env.example`).
5. Scripts.
6. Architecture map (one paragraph).
7. Testing.
8. Deployment (TODO is better than nothing).

### 5.2 Inline documentation

- Every service function gets a one-line doc comment.
- Schemas with non-obvious rules get a comment explaining why.
- No commented-out code in committed files.

---

## 6. TypeScript / typed languages

- New projects use static typing from day one. (For this Python repo: use type hints + mypy/pyright.)
- Strict mode on. No `any` (or untyped `dict`) without a comment.
- Types for external input come from your validation schemas, not hand-written.

---

## 7. Testing

- New features ship with at least one test.
- Priorities: integration tests for routes (one per failure mode + happy path), unit tests for non-trivial services, E2E for critical flows.
- Tests run in CI on every PR.

---

## 8. Git workflow (even solo)

- `main` is protected in spirit. No direct commits.
- Branch naming: `<type>/<short-description>`.
- Commits are small and focused. Imperative mood.
- Every change lands via a PR with a description that answers: what, why, how to test, follow-ups.
- Review your own diff before merging.

---

## 9. Secrets and environment

- `.env.example` committed and complete. `.env` gitignored.
- At app boot, validate env vars and refuse to start if required vars are missing.
- Never log env vars. Never put them in client-side code.
- Production secrets in a secrets manager. Rotate anything that may have leaked.

---

## 10. Logging and observability

- Structured logger, not print/console.log in production.
- Every request gets a request ID; it appears in every log line for that request.
- Never log passwords, tokens, API keys, full credit card numbers, full SSNs.
- Log enough to debug at 3am: method, path, status, duration, user id, request id.

---

## 11. Dependencies

- Before adding: maintained? widely used? known CVEs?
- Pin versions. Run audit before each release.

---

## 12. AI-assisted coding specifics (rules for Claude on this repo)

1. I do not claim a task is done until I have walked through the unhappy paths from §4.3 and confirmed they are handled.
2. I do not add a new route without adding its validation schema and auth in the same change. If the user says "add auth later," I push back once and add a `# TODO(security):` comment if they insist.
3. I do not edit auth, config, or payment-related files without re-reading this file first.
4. I do not commit to `main`. I create a feature branch and open a PR.
5. I read existing code before adding a new pattern.
6. I surface security/data-integrity risk explicitly in PR descriptions and chat replies, not as a footnote.
7. I prefer small, reviewable changes. >5 files or >300 lines = propose splitting.

---

## 13. Override syntax

If the user tells me to skip a rule:

1. I restate the rule and the concrete risk.
2. I ask: *"To confirm: you want me to ship this without <rule>, accepting <specific risk>. Proceed?"*
3. If confirmed, I add a `RULE-OVERRIDE` comment at the site of the skip with date, risk accepted, and a follow-up reference.
4. I add a `TODO.md` entry so the skipped rule surfaces at review time.

Overrides are never silent. Overrides are never implied. Overrides are always written down.

---

## 14. When in doubt

- Secrets, money, or personal data involved? Assume worse. Ask before acting.
- Rule feels like it's getting in the way? Re-read §0.
- Feature "works but feels wrong"? Walk through §4.3 again.

End of rules.
