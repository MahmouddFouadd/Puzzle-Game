# Phase 0.9.1-B — Release Decision

**Branch:** `phase-0.9.1-b/asset-security-remediation`
**Base commit:** `4db18e4e0166de5927ab96ad9a40d624f6f2ada2`
**Date:** 2026-11-29

## Decision: **CONDITIONALLY READY — USER APPROVAL REQUIRED**

The uploader is ready for staging **only** after the product owner explicitly accepts the two
BLOCKED/conditional items below. It is **not** production-ready.

### Fixed (no approval needed)
- F-1 UPDATE namespace escape — `0042`.
- F-5 referenced-asset deletion — `0043` trigger + deferred cleanup queue.
- F-4 replace/remove interleaving — compensation + idempotent queue.
- F-8 double extension / malformed names — `imageSignature.ts`.

### Accepted with approval required
- F-2/F-3 cross-case writes and listing scope — consistent with the content-wide `story.manage`
  model in `0012`. Approve or request per-case tenancy (out of scope here).
- Public bucket / draft exposure — leak-only exposure of draft assets by exact URL. Approve or
  authorise a private-bucket follow-up (impacts published rendering, existing absolute URLs,
  Detective Mode, admin previews, mobile clients). Bucket visibility is **not** changed in this phase.

### Blocked (must be resolved or explicitly accepted before staging)
- F-6/F-7 real content validation — magic-byte checks are client-side only; no Edge Function or
  server-side upload endpoint exists in this repository. The bucket's `allowed_mime_types` and
  `file_size_limit` are the only server-side controls. **Either** accept client-side magic bytes as
  the interim control, **or** authorise a follow-up phase adding a server-side validator. Do not
  pretend the client check is a server boundary.
- Hosted verification — real upload, `nosniff`/served content-type, duplicate 409, list denial,
  signed-in AR/EN walkthrough, screenshots, APK build. None could be executed in this environment.

### Guardrails honoured
- No production/staging SQL, no `supabase db push`, no deployment, no merge, no push to `main` or
  `shared/development`, no APK publication, no secret changes.
- `0036` and the Phase 0.9 grading fix were not modified; new migrations are sequential (0042, 0043).
- Audit reports and the original commit are preserved unchanged.

### Required before pushing the isolated branch
1. Product owner decision on the two BLOCKED items above (record in this file).
2. Hosted smoke test per `PHASE_0_9_1_A_TEST_EVIDENCE.md` §5 and `PHASE_0_9_1_B_TEST_EVIDENCE.md` §4.
3. Then push `phase-0.9.1-b/asset-security-remediation` only; open a draft PR to `shared/development`
   (never merge) under the owner's release approval.
