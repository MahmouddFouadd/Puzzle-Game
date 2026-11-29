# Phase 0.8 — Release Checklist

**Applies to:** `b53e174` (web) — database Package A (`0040`) + Package B (`0035–0039`) — Android debug/release APKs
**Status:** 🚫 **NOT AUTHORIZED TO DEPLOY.** This document becomes actionable only after a human approves conditions C1–C3 (and accepts or closes C4–C7).
**Evidence base:** `PHASE_0_8_PRODUCTION_READINESS_REPORT.md` §1–§7.

Legend: `[x]` done and evidenced · `[ ]` open · **A** = automated, already covered by a suite · **M** = manual, a human must perform it.

---

## 1. Approval gates (all must be ticked by a named human)

| # | Gate | Status |
| --- | --- | --- |
| G1 | Phase 0.7 backup verified (`SHA256SUMS` + `git bundle verify`) | `[x]` 2026-11-29, all 3 OK |
| G2 | CI green on the exact release SHA (`46249842027`) | `[x]` success |
| G3 | A **second, fresh** backup of `all-refs.bundle`, working tree, `.verify-tools/` taken **after** the last code change | `[ ]` |
| G4 | C1 accepted: database ships **before** the web | `[ ]` |
| G5 | C2 accepted: Pages + DB rollback procedure approved | `[ ]` |
| G6 | C3 accepted: PITR/Backup confirmed; Package A/B rollback artifacts captured | `[ ]` |
| G7 | C4 decided: staging project **or** written acceptance of untested Storage/Realtime | `[ ]` |
| G8 | C5 decided: npm advisory risk accepted or upgrade scheduled | `[ ]` |
| G9 | Release window + operator named; `main` frozen (no other merges) | `[ ]` |

> **G9 matters:** `push: main` *is* the deploy. Any unrelated merge during the window would ship unreviewed code.

---

## 2. Release order (non-negotiable)

```
1. Package A  (0040)              ── independent, instantly reversible
2. Package B  (0035 → 0036 → 0037 → 0038 → 0039)
3. Post-migration verification     (§4 below)
4. Push main → Cloudflare deploy   (only now; push == deploy)
5. Post-deploy web verification    (§5 below)
6. Android debug APK (push already built it) → install test
7. Android release APK             (separate approval, separate workflow)
```

**Why this order:** the client at `b53e174` submits `{option_ids}`, `{evidence_ids}`, `{order}`, `{a,b}`, `{value}`. Production's pre-`0036` grader recognises none of them and marks them wrong (report §5). Database-first is safe; web-first is a broken release.

---

## 3. Pre-release verification (re-run, do not reuse old output)

| # | Step | Type |
| --- | --- | --- |
| 3.1 | `sha256sum -c backup/<latest>/SHA256SUMS` | A |
| 3.2 | `git bundle verify backup/<latest>/all-refs.bundle` | A |
| 3.3 | `git rev-parse HEAD` equals the approved SHA | A |
| 3.4 | `git fetch && git status` — clean, no drift | A |
| 3.5 | `sh supabase/tests/run_all.sh` exit 0 (134 assertions) | A |
| 3.6 | `sh supabase/tests/run_detective.sh` exit 0 (30 assertions) | A |
| 3.7 | `bash .verify-tools/audit.sh` → `AUDIT_STATUS=0` | A |
| 3.8 | `node .verify-tools/http_tests.mjs` → 38/38 | A |
| 3.9 | `npx vitest run` → 148/148 | A |
| 3.10 | `npx tsc --noEmit` → exit 0 | A |
| 3.11 | `npm run build` → exit 0; `dist/_headers` and `dist/_redirects` present | A |
| 3.12 | Record the SHA-256 of each of the 6 migration files and compare to the Package docs | A |

---

## 4. Database verification after each package (must be run by the operator)

| # | Check | Type |
| --- | --- | --- |
| 4.1 | `supabase_migrations.schema_migrations` unchanged except deliberate inserts; **never** run `supabase db push` (report §4) | M |
| 4.2 | Package A: `join_room` re-join by an existing member succeeds **and** `joined_at` is unchanged | M |
| 4.3 | Package A: `pgrst_ddl` reload — new `join_room` visible | M |
| 4.4 | Package B: `apply_score` `has_function_privilege('authenticated', …, 'EXECUTE')` = **false** | A (SQL) |
| 4.5 | Package B: TRUNCATE no longer granted to `anon`/`authenticated` on non-Detective tables | A (SQL) |
| 4.6 | Package B: `detective_submissions` unique constraint exists; duplicate insert returns `{duplicate:true}`, not an error | A (SQL) |
| 4.7 | Package B: `detective-case-assets` bucket is `public`; a `public_title` is readable by anon, `hidden` content is not | M |
| 4.8 | Package B: one `MULTIPLE_SELECT` and one `EVENT_ORDERING` answer submitted through the API is graded **correct** | M |
| 4.9 | Rollback rehearsal on a throwaway copy: drop the `0040` function → re-apply `0032` → still works | M |

---

## 5. Post-deploy web verification

| # | Check | Type |
| --- | --- | --- |
| 5.1 | `curl -I https://<host>/` → 200, `Content-Type: text/html`, CSP header present | A |
| 5.2 | `curl -I https://<host>/detective/anything` → 200 (SPA fallback, not 404) | A |
| 5.3 | Browser console: no CSP violations, no failed chunk loads | M |
| 5.4 | Admin login succeeds; a non-admin account cannot reach `/admin/*` | M |
| 5.5 | Rollback rehearsal: note the previous deployment ID **before** deploying | M |

---

## 6. Smoke-test plan

### 6.1 Already automated (do not repeat manually unless a failure appears)

| Area | Coverage | Evidence |
| --- | --- | --- |
| RLS / hidden-content redaction | 134 + 30 SQL assertions incl. cross-room and cross-tenant denials | Stage 1/2 |
| Duplicate submission handling | unique constraint + `{duplicate:true}` path | Stage 2 |
| Scoring, penalties, hints, `apply_score` authorization | SQL assertions + concurrency (10/10) | Stage 1/2 |
| Captain / membership authorization | PostgREST matrix + SQL | 38/38 |
| Join / reconnect / PIN rate-limit | `rooms_lifecycle` + HTTP | Stage 2, HTTP 38/38 |
| Role-based payload filtering | PostgREST JWT scenarios | 38/38 |
| Client validation, shuffle determinism, RTL helper logic | Vitest | 148/148 |

### 6.2 Manual tests still required (no automated substitute exists)

Organise as one session with: 1 admin, 2 players in one room, 1 outsider, 1 Android device.

| ID | Test | Steps | Expected | Type |
| --- | --- | --- | --- | --- |
| S1 | Admin login + RBAC | Sign in as admin; sign in as a normal user and try `/admin` | Admin pages load; normal user is redirected/denied; no admin data in responses | M |
| S2 | Story create/edit/publish | Create a story, save draft, edit, publish, unpublish | State transitions persist; draft invisible to players; publish makes it joinable | M |
| S3 | Detective Studio case creation | Create case → stages → questions → evidence → publish | Case appears in the catalog only after publish | M |
| S4 | Asset upload | Upload cover art, a story image and a PDF evidence item | Upload succeeds; **anon can read** published assets; hidden evidence content is not returned to players | M |
| S5 | Player join (fresh) | Player 1 joins by code with name + PIN | Joins once; `joined_at` set; room visible to other members | M |
| S6 | Player reconnect | Player 1 drops out, rejoins with the same name/PIN | Rejoins **without** a duplicate member row; `joined_at` preserved; score preserved | M |
| S7 | Team creation + captain auth | Player 1 creates a team; Player 2 tries to rename the team | Player 1 succeeds; Player 2 rejected | M |
| S8 | Evidence discovery | Inspect scene, discover clues | Discovered clues persist; undiscovered clues never appear in the payload | M |
| S9 | Hidden-content redaction | Inspect the network payload as a player | No `answer_key`, no `explanation`, no `hidden` fields | M |
| S10 | All five hybrid question types | Answer MULTIPLE_SELECT, EVIDENCE_IDENTIFICATION, EVENT_ORDERING, EVIDENCE_COMPARISON, CONFIDENCE | Each graded as intended (this is the F1 regression check) | M |
| S11 | Scoring + hint | Answer correctly, answer wrongly, request a hint | Points/penalty match the key; hint cost applied once | M |
| S12 | Duplicate submission | Submit the same answer twice (double-tap) | Second call returns the first result; score changes **once** | M |
| S13 | Realtime sync | Player 1 answers while Player 2 watches the board | Player 2's board updates without a manual refresh; both show the same score | M |
| S14 | Arabic RTL | Switch to AR | Layout mirrors, text right-aligned, no clipped strings, numerals readable | M |
| S15 | English LTR | Switch to EN | No residual RTL artifacts; date/number formatting sane | M |
| S16 | Mobile responsive (web) | 360×640, 390×844, 768×1024 | No horizontal scroll; tap targets ≥ 44 px; modals usable | M |
| S17 | Android install | Install the debug APK on a real device | Installs, launches, no cleartext errors | M |
| S18 | Android login + navigation | Log in, open a room, play one stage, background/foreground the app | Session survives backgrounding; bundled assets load; no mixed-content errors | M |
| S19 | Android ↔ web parity | Same account on APK and browser in one room | Both see the same state; no duplicate member rows | M |
| S20 | Failure path | Block network mid-answer | Visible error, no silent data loss, retry succeeds | M |

`S10` and `S6` are the two highest-value manual checks: they are the exact behaviours the two packages change.

---

## 7. Rollback triggers and actions

| Trigger | Action | Bound |
| --- | --- | --- |
| Any 5xx or blank page after deploy | Promote the previous Pages deployment (dashboard → Deployments → previous → *Rollback*) | < 10 min |
| Detective answers graded wrong for new types | Roll back the web; database rolls forward only (`0036` is additive) | < 15 min |
| `join_room` errors after Package A | Re-apply `0032` (captured body) | < 5 min |
| Duplicate-answer violations after `0037` | `ALTER TABLE detective_submissions DROP CONSTRAINT …` | < 5 min |
| Elevated-role errors after `0038` | Restore the captured `apply_score` body — **do not** re-grant `EXECUTE` | < 10 min |
| Storage 403s after `0035` | Restore captured bucket policies and flags; **never** drop the bucket | < 20 min |
| APK crashes | Withdraw the artifact; the web keeps working (APK is a separate snapshot) | immediate |

---

## 8. Sign-off

| Role | Name | Decision | Date |
| --- | --- | --- | --- |
| Engineering | | | |
| Database | | | |
| Product / release owner | | | |

**Until G3–G9 are ticked, this release remains: NO-GO.**
