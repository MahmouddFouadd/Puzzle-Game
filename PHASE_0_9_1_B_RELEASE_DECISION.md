# Phase 0.9.1-B — Release Decision

**Branch:** `phase-0.9.1-b/asset-security-remediation`
**Base commit:** `4db18e4e0166de5927ab96ad9a40d624f6f2ada2`
**Date:** 2026-11-29

## Decision: **CONDITIONALLY READY — USER APPROVAL REQUIRED**

The uploader is ready for staging **only** after the owner records the two approval items below and the
hosted checks are run. It is **not** production-ready.

### Fixed (no approval needed)
- F-1 UPDATE namespace escape — `0042` (UPDATE requires OLD and NEW keys to pass the grammar helper).
- F-5 referenced-asset deletion — `0043` reference-count trigger + deferred cleanup queue.
- F-4 replace/remove interleaving — compensation + idempotent, retryable queue.
- F-6/F-7 real content validation — `0044` removes the client INSERT policy and the
  `detective-asset-upload` Edge Function validates the bytes server-side before writing with the
  service role. The browser copy in `imageSignature.ts` is documented as advisory only.
- F-8 double extension / malformed names — rejected by the endpoint (authoritative) and in the editor.

### Accepted with approval required
- F-2/F-3 cross-case writes and listing scope — consistent with the content-wide `story.manage` model
  in `0012`. Approve or request per-case tenancy (out of scope here).
- Public bucket / draft exposure — leak-only exposure of draft assets by exact URL. Approve or authorise
  a private-bucket follow-up (impacts published rendering, existing absolute URLs, Detective Mode,
  admin previews, mobile clients). Bucket visibility is **not** changed in this phase.

### Blocked (must be resolved or explicitly accepted before staging)
- **Edge Function runtime verification.** The handler, the service-role upload and the
  401/403/413/415 responses cannot be executed here (no Deno runtime, no hosted project). Its validator
  (24 tests) and body limiter (4 tests) do run under Vitest. Deploy the function and smoke-test it before
  the studio relies on it; `0044` fails closed without it.
- **Deployment order (operational).** Deploy `detective-asset-upload`, then apply `0044`. Applying `0044`
  first makes every upload fail with `upload_failed` / `uploader_unavailable` (retryable, no data loss).
- **Hosted verification.** Real upload, `nosniff`/served content-type, duplicate handling against the real
  service, list denial, signed-in AR/EN walkthrough, screenshots, APK build. None could be executed here.

### Guardrails honoured
- No production/staging SQL, no `supabase db push`, no deployment, no merge, no push to `main` or
  `shared/development`, no APK publication, no secret changes.
- `0036`/`0041` were not rewritten; new migrations are sequential and additive (0042, 0043, 0044).
- Audit reports, the original Phase 0.9.1 commit and the audit harness are preserved.
- No atomicity across PostgreSQL and Supabase Storage is claimed anywhere in this phase.

### Required before staging
1. Owner records a decision on the two approval items above in this file.
2. Deploy `detective-asset-upload` to staging, apply migrations, run the hosted smoke test in
   `PHASE_0_9_1_B_TEST_EVIDENCE.md` §4.
3. Open a draft PR from `phase-0.9.1-b/asset-security-remediation` to `shared/development` (never merge)
   under the owner's release approval.
