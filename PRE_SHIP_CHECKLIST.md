# Pre-ship checklist

> Run through this before saying "done" on any feature, fix, or refactor. If any box is unchecked, the work is not shipped.

## Auth & authz

- [ ] Every new or modified route has auth (or is explicitly commented `# PUBLIC: <reason>`).
- [ ] Every admin-only route has an extra role check.
- [ ] Every route that acts on user-owned data checks ownership in the service.
- [ ] No secret keys, tokens, or passwords appear in API responses, logs, or client bundles.
- [ ] For payment routes: webhook signatures verified; secret keys read from env only.

## Input validation

- [ ] Every new route has a schema for body / query / params.
- [ ] Strings have min and max; numbers have bounds; IDs match a format.
- [ ] Enums are a fixed set, not free text.
- [ ] Money is integer cents, never floats.
- [ ] Invalid input returns 400 with a structured error, not a 500.

## Unhappy paths (try to break it)

- [ ] Empty body → 400, not 500.
- [ ] Body with extra fields → handled predictably.
- [ ] Wrong types → 400.
- [ ] No token → 401.
- [ ] Valid token but not the owner → 403.
- [ ] Non-existent resource → 404.
- [ ] Duplicate → 409 or clear error.
- [ ] DB connection killed mid-request → clean 5xx, no crash, no hang.

## Output

- [ ] Responses do not leak passwordHash, stripeCustomerId, internal IDs, or other private fields.
- [ ] Error responses do not include stack traces in production.

## Types

- [ ] No new untyped values without a comment explaining why.
- [ ] Types for external input come from validation schemas.
- [ ] Type checker passes.

## Tests

- [ ] At least one integration test for the new/changed route: happy path + one auth failure + one validation failure.
- [ ] Full test suite passes locally.

## Docs

- [ ] If I added an env var, it's in `.env.example` with a description.
- [ ] If I added a script/command, it's in the README.
- [ ] New concepts (entity, pattern, middleware) are documented.

## Git & review

- [ ] Work is on a feature branch, not `main`.
- [ ] Commits are small with imperative-mood messages.
- [ ] PR description: what, why, how to test, follow-ups.
- [ ] I re-read my own diff top-to-bottom.

## Secrets & config

- [ ] No `.env` committed.
- [ ] No hard-coded secret, API key, or credential in source.
- [ ] App boots successfully with only the vars listed in `.env.example`.

## Observability

- [ ] Every log line has a request id and a user id (when authenticated).
- [ ] No stray print/console.log left behind.
- [ ] No PII or secrets in logs.

## Final gut check

- [ ] If this shipped to a paying customer tonight and broke at 3am, could the on-call engineer understand what happened from the logs alone?
- [ ] If an attacker found this endpoint tomorrow, is there anything here that would let them read/modify data they shouldn't?
- [ ] Would I be comfortable if my fellow developer reviewed this and wrote another feedback doc?

If all three answers are yes, it ships.
