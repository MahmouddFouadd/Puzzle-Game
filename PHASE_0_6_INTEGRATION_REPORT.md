# Phase 0.6 — Integration Readiness & Cross-System Verification

**Repository:** `MahmouddFouadd/Puzzle-Game`
**Integration commit under test:** `b53e17470c6643b9563d15bd2485edca2e4806a9` (`phase-0.5/sql-harness-repair`)
**Parent baseline:** `7f1e472db2d70c8d48f0394593617f35592dfb95` (`main`)
**Date:** 2026-11-29
**Mode:** verification only. No migration applied to production, no deploy, no merge, no push, no branch deleted or force-updated.

---

## 0. Verdict

| Question | Result |
| --- | --- |
| Is Phase 0.5 (`b53e174`) a clean fast-forward onto `main`? | **Yes** — `main` is an ancestor, 4 commits ahead, 6 files, `+704 / -3` |
| Do all SQL suites pass on PostgreSQL 16? | **Yes** — 2 stages, 12 suites, 164 assertions, 31 expected denials |
| Does `0040` fix the real production function? | **Yes** — the production bug is reproduced exactly, then fixed; signature/owner/SECURITY DEFINER/ACL unchanged |
| Are existing `join_room` callers compatible? | **Yes** — one caller, identical RPC name/args/return shape |
| Does `join_room` work through real PostgREST HTTP with real JWTs? | **Yes** — 38/38 scenarios |
| RLS / cross-user isolation | **Pass** (one nuance documented in §7) |
| Web + Android client compatibility | **Web verified**; Android runs the same bundle (no native RPC) |
| Vitest / TypeScript / production build | **Pass** — 148/148 tests, `tsc` clean, build OK |
| GitHub Actions on `b53e174` | **Success**, 14/14 steps |
| **Ready for explicit approval?** | **Yes for the Phase 0.5 merge. One Critical open production defect (§9 F1) requires a separate deployment approval.** |

Two blockers were found and are **not** integration failures — they are release decisions that need explicit approval:

1. **Production is currently broken for every returning room member** (`join_room` reconnect raises `column "id" does not exist`). `0040` fixes it. No migration in this phase has been applied to production.
2. `fix/admin-dashboard-apk-routing` has 2 genuinely unmerged commits that **conflict** and are **superseded** by `94366cb` on `main`. It must not be merged as-is.

---

## 1. Environment & method

| Component | Version | Note |
| --- | --- | --- |
| PostgreSQL | **16.16** | Matches the `postgres:16` service container the workflow pins |
| PostgREST | **12.2.3** | Same major as Supabase's PostgREST |
| Node | 24.22.1 | |
| OS | Linux, no root | PostgreSQL/PostgREST installed userspace (`micromamba`, static binary) |

Production `join_room` was verified **without touching production**: the repo's own Phase 0.1/0.2 audits state that `0001→0033` reproduces the exact production schema (because `0034`/`0036` were never deployed), and that production's `join_room` is the `0032` body re-captured verbatim. A `prod_sim` database was built from exactly `0001→0033` and the defect demonstrated there (§5).

**Limitations (stated, not hidden):**

* No production Supabase credentials are available in this workspace, so production was not queried live. Verification uses the recorded read-only audit plus byte-exact reproduction on `0001→0033`.
* PostgREST ran with a test-only JWT-aware `auth.uid()` overlay (reads `request.jwt.claims->>'sub'`), not Supabase GoTrue. The RPC contract, RLS, grants and roles are production-identical.
* Android was not built or installed (no Android SDK here). It was verified structurally: **there is no native `join_room`/Supabase code in `android/`** — the APK is a Capacitor `BridgeActivity` loading the same web bundle.

---

## 2. Branch audit — every branch preserved

`git fetch origin '+refs/heads/*:refs/remotes/origin/*'` recovered all heads. Remote tips:

| Branch | Tip | vs `main` (behind/ahead) | Status |
| --- | --- | --- | --- |
| `main` | `7f1e472` | 0 / 0 | baseline |
| `overhaul/security-increment-1` | `7f1e472` | 0 / 0 | **identical to main** (0 unique commits) |
| `phase-0.5/sql-harness-repair` | **`b53e174`** | 0 / **4** | integration candidate, fast-forward |
| `ccr-62950cb5-i5oqn9` | `e8c72e6` | 7 / 0 | fully merged (ancestor of main) |
| `feature/content-studio` | `0542080` | 66 / 0 | fully merged |
| `feature/detective-mode` | `e554fd6` | 60 / 0 | fully merged |
| `fix/admin-dashboard-apk-routing` | `188cbf2` | 61 / **2** | **2 unmerged commits — see §9 F4** |

Phase 0.5 introduces exactly 4 commits and 6 files:

```
04de710 test(sql): repair the official harness and cover same-key concurrency
6beffe9 ci(sql): gate both official SQL stages on PostgreSQL 16
beebcd4 fix(sql): repair room member rejoin and enforce strict CI
b53e174 ci(sql): let the dblink suites authenticate inside the service container
```

```
.github/workflows/sql-tests.yml                          | 288 +++++
supabase/migrations/0040_room_member_rejoin_fix.sql      |  41 +++
supabase/tests/detective_concurrency.sql                 | 158 +++
supabase/tests/rooms_lifecycle.sql                       | 145 +++
supabase/tests/run_detective.sh                          |  12 +-
supabase/tests/stub_supabase_schemas.sql                 |  63 +-
6 files changed, 704 insertions(+), 3 deletions(-)
```

**Mobile Overhaul and Phase 0.3 work is untouched**: `overhaul/security-increment-1` is byte-identical to `main`, and no command in this phase wrote to any branch other than the verification branch `phase-0.6/integration-verify` (created at `b53e174`).

---

## 3. Migrations 0035–0040 reviewed together

### 3.1 The "0034 gap" is a renumbering, not a hole

`supabase/migrations/` has **39 files** and jumps `0033 → 0035`. The missing number is explained by the file itself:

> `0036_detective_scoring_integrity.sql` — *"Why this file exists instead of 0034: 0034 was written against the repository's pre-hotfix bodies (0021/0029). Production runs `detective_inspection_stage_and_score_guard_20261128` … Deploying 0034 unchanged would have DELETED all of that."*

The Phase 0.1 audit (written when the file was still called `0034`) lists `0034_detective_scoring_integrity` as **NOT APPLIED** in production, and confirms `0001→0033` is the exact production schema. `0034` was never shipped; its content was rebased into `0036` and split across `0036–0039`.

**Consequence:** a gap-free numbering is cosmetic. No migration is missing. Do not create a `0034` file — that would collide with the recorded history in `supabase_migrations.schema_migrations`.

### 3.2 Ordering and dependencies

| File | Depends on | Idempotent? | Notes |
| --- | --- | --- | --- |
| `0035_detective_public_case_assets` | `storage.buckets/objects`, `public.has_permission` | **Yes** (`on conflict do update`, `drop policy if exists`) | Reproduces production migration `detective_case_public_media_20261128`. Corrects the bucket policy from the non-existent `detective.manage` to `story.manage` (production consequence: only SUPER_ADMIN could upload; after 0035 CONTENT_EDITOR/ADMIN can — consistent with every other Detective studio policy). |
| `0036_detective_scoring_integrity` | `0021`/`0029`/`0030` function bodies; **pairs with 0037** | **Yes** (only `create or replace function`) | Adds `detective_lock_session`, redefines `detective_inspect`, `submit_detective_answer`, `detective_use_hint`, `detective_submit_verdict`, `detective_finish`. Handles `unique_violation` generically → does not require the constraint to exist, but is only fully effective with 0037. |
| `0037_detective_submissions_unique` | `0036` (**must ship together**) | **No — by design** | Pre-flight duplicate guard, then `alter table … add constraint`. Re-running fails with `relation "…_key" already exists` (verified, §6). Header: *"Deploy ONLY together with 0036, which maps SQLSTATE 23505 back to an idempotent `{duplicate:true}` reply."* |
| `0038_apply_score_authorization` | `teams`, `team_members`, `team_game_states`, `has_permission` | **Yes** | Revokes first, redefines, revokes again. Closes the out-of-band `authenticated` EXECUTE grant on `apply_score` found in production; authority moves in-function (staff `game.control`, or the team's own captain who is a member). |
| `0039_revoke_truncate_public` | every `public` table | **Yes** | Schema-wide TRUNCATE revoke (0031 covered `detective_%`, 0020 covered `bakasa_%`). Verified effective: 0 of 86 tables grant TRUNCATE to `authenticated` after a clean run. |
| `0040_room_member_rejoin_fix` | `0006` schema (`rooms`, `room_members`, `room_secrets`, `security_events`, `profiles`) | **Yes** | **Independent of 0035–0039.** Forward-fixes `0032`'s `join_room`; `0032` is left as applied. |

**Ordering is safe and linear.** `0040` has no dependency on the Detective migrations, and `0035–0039` have no dependency on `0040`. They can be deployed in number order in one batch, or `0040` can be deployed alone as an emergency fix (§11).

---

## 4. `0040` reviewed line by line against the real function

The only behavioural change is the reconnect branch:

```sql
-- 0032 (production today) — references a column that does not exist
update room_members set display_name = v_name where id = m.id;

-- 0040 — composite key of the calling member
update public.room_members
   set display_name = v_name
 where room_id = r.id
   and user_id = auth.uid();
```

Everything else is preserved byte-for-byte in behaviour: `not_authenticated` guard, name validation (`1..40`, **moved before** the `profiles` write so a blank name no longer mutates the profile), `profiles.display_name` refresh, room lookup, `PENDING`/`ACTIVE`/`REJECTED` mapping, `closed` check, PIN hash comparison (`sha256(pin || room_id)`), 5-failures-in-10-minutes rate limit, `security_events` insert, `room_event('player_joined')`, and the `admin_controlled_joining → PENDING` insert. Grants are re-issued identically (`revoke … from public, anon` / `grant … to authenticated`).

---

## 5. `0040` against the actual production function and schema

### 5.1 Production schema (reproduced from `0001→0033`)

```
                                   Table "public.room_members"
    Column    |           Type           | Nullable | Default
--------------+--------------------------+----------+---------
 room_id      | uuid                     | not null |
 user_id      | uuid                     | not null |
 display_name | text                     | not null |
 status       | text                     | not null |
 joined_at    | timestamp with time zone | not null | now()
Indexes:
    "room_members_pkey" PRIMARY KEY, btree (room_id, user_id)
```

Production `join_room` body contains the broken statement:

```sql
select (position('where id = m.id' in prosrc) > 0) from pg_proc where proname='join_room';
-- t
```

### 5.2 Live failure reproduced on the production state

```
 NEW MEMBER JOIN   -> joined
psql:...: ERROR:  column "id" does not exist
LINE 1: ...pdate room_members set display_name = v_name where id = m.id
QUERY:  update room_members set display_name = v_name where id = m.id
CONTEXT:  PL/pgSQL function join_room(text,text,text) line 11 at SQL statement
 rows=1 name=First Name
```

A **first** join succeeds; **any join by an existing member fails** — which is exactly the reconnect/refresh path the app calls on `/join` every time a player returns to a room they are already in. In production this surfaces to the client as a database error on an RPC that the app assumes cannot fail (`rpc()` throws on `error`).

### 5.3 After applying only `0040` to the same production-state database

```
 room created: PR-VWRVT3
 NEW MEMBER JOIN   -> joined
 MEMBER RECONNECT  -> joined
```

Interface unchanged:

| Property | Before 0040 | After 0040 |
| --- | --- | --- |
| Signature | `join_room(text,text,text)` | **same** |
| Return | `jsonb` | **same** |
| Owner | `postgres` | **same** |
| `prosecdef` (SECURITY DEFINER) | `t` | **same** |
| ACL | `{postgres=X/postgres,authenticated=X/postgres}` | **same** (anon/PUBLIC still revoked) |

---

## 6. Migration applicator behaviour measured

| Migration | Re-applied twice | Result |
| --- | --- | --- |
| 0035 | exit 0 | idempotent |
| 0036 | exit 0 | idempotent |
| 0038 | exit 0 | idempotent |
| 0039 | exit 0 | idempotent |
| 0040 | exit 0 | idempotent |
| **0037** | **exit 3** | `ERROR: relation "detective_submissions_session_question_user_key" already exists` — intentional; apply once via a migration runner |

---

## 7. RLS and cross-user isolation (over real HTTP)

| Check | Result |
| --- | --- |
| Non-member reading `room_members` for a room | `[]` — denied |
| Member reading the roster of **their own** room | 2 rows (both members) — **by design** (`room_members_read`: `user_id = auth.uid() OR is_room_member(room_id) OR has_permission('room.manage')`). The Lobby needs teammate names. |
| Member PATCHing another member's row | `200` with **0 rows updated**; target name unchanged (no UPDATE policy) |
| `room_secrets` (PIN hashes) through the API | `[]` — no policy, unreadable even for members |
| `security_events` as a player | `[]` — gated behind `has_permission('report.view')` |
| Staff reading `security_events` | 6 rows — correct |
| `authenticated` holding TRUNCATE | **0 of 86** tables after a clean migration run (0039 effective) |
| `anon` executing `join_room` | `401` — `permission denied for function join_room` |
| PUBLIC executing `join_room` | `false` |
| JWT with `role=authenticated` but no `sub` | `400 not_authenticated` |
| Second user joining | First member's row untouched (name, status, `joined_at` preserved) |

---

## 8. `join_room` over real PostgREST HTTP — 38/38

Authenticated JWTs (HS256, `role=authenticated`, `sub=<uuid>`), real PostgREST 12.2.3, real RLS, real grants.

| Group | Scenarios | Result |
| --- | --- | --- |
| Auth surface | anon denied; no-`sub` rejected; blank name rejected before room lookup | 4/4 |
| Room creation | open / admin-controlled / PIN / `pin_required` | 4/4 |
| New member & reconnect | join, idempotent rejoin, reconnect with new name, `joined_at` preserved, profile refreshed, single row, no duplicate | 7/7 |
| Pending members | pending, pending rejoin, one `PENDING` row, name refreshed, no team-list access | 5/5 |
| PIN protection | preview hides title, `bad_pin`, `joined`, reconnect without PIN, name updated | 5/5 |
| Rate limiting | 5×`bad_pin` then `too_many_attempts`; 5 `pin_fail` events recorded (DB cross-check) | 2/2 |
| Isolation | roster scoping, non-member denial, foreign PATCH 0 rows, `room_secrets` hidden, `security_events` hidden | 5/5 |
| Outcome statuses | `not_found`, `closed` (cancelled room), `rejected` (removed player) | 3/3 |

Exact records (abridged):

```
PASS new member joins open room -> joined + room_id :: {"status":"joined","room_id":"4bc9719d-…"}
PASS reconnect updates display_name on the existing row :: {"display_name":"Second Name",…}
PASS reconnect preserves joined_at (composite key intact) :: 2026-11-29T11:02:13.554233+00:00 -> …same
PASS correct PIN after 5 failures -> too_many_attempts :: {"status":"too_many_attempts"}
PASS cancelled room -> closed :: {"status":"closed"}
PASS removed player re-joining -> rejected :: {"status":"rejected","room_id":"4bc9719d-…"}
SUMMARY total=38 passed=38 failed=0
```

PostgREST served at the root path (`/rpc/…`) — the `/rest/v1` prefix belongs to Supabase's proxy, not PostgREST itself.

---

## 9. Findings & risk register

### F1 — CRITICAL, live in production: room reconnect is broken

Production `join_room` (the `0032` body) references `room_members.id`, a column that does not exist. Every join by an existing member raises `column "id" does not exist`. New members are unaffected. **Fix is `0040`, verified in §5 and §8.** No production migration has been applied in this phase.

### F2 — HIGH: `0035–0039` are undeployed, and `0036`/`0037` are coupled

`0037` is deliberately non-idempotent and must be deployed with `0036`. Deploying `0037` alone leaves the `23505` path unmapped (raw error to the client); deploying `0036` alone leaves the constraint absent (duplicate submissions remain possible under concurrency). Deploy them together, in order.

### F3 — MEDIUM: the SQL harness masks `0039`

`supabase/tests/{lifecycle_and_security,rooms_lifecycle,game_engine,player_hosted_rooms}.sql` each begin with `grant all on all tables in schema public to authenticated`, which **re-grants TRUNCATE** after `0039` has revoked it. A clean database shows 0/86 tables with TRUNCATE; after the suites run it shows 86/86. The migration is correct; the harness's own setup re-opens the hole it is meant to demonstrate. Recommend asserting the TRUNCATE posture **before** the suites grant `ALL` (a comment-level fix, not a security bug in the product).

### F4 — MEDIUM: `fix/admin-dashboard-apk-routing` must not be merged as-is

Its 2 unmerged commits (`e1d4b43`, `188cbf2`) change `defaultLandingPath`/`defaultAuthenticatedPath` to send admin→`/admin` and user→`/join`. `main` already carries the same admin intent, deliberately ported by `94366cb` ("Ports the admin landing change from PR #16 onto current main **without reverting the Friends Zone home**"), which keeps the player landing at `/`. A dry-run merge conflicts in `src/lib/appVariant.ts`:

```
CONFLICT (content): Merge conflict in src/lib/appVariant.ts
```

The branch is **superseded**. Preserve it; do not merge it; do not delete it without the owner's decision.

### F5 — INFO: `overhaul/security-increment-1` is an alias of `main`

0 unique commits (`7f1e472`). Nothing to merge; nothing lost.

### F6 — INFO: production migration history is non-linear

`0031` was applied **before** `0029`/`0030`, which is why a duplicate `detective_revoke_truncate_all` row exists. End state is correct. A naive `supabase db push` cannot reproduce the recorded history; use the repo order (`0035→0040`) for the new batch and keep the history rows as they are.

---

## 10. Test evidence

### 10.1 SQL — Stage 1 (`run_all.sh`)

```
STAGE1_EXIT=0
suites: lifecycle_and_security, rules_overrides, rules_frozen_when_published, rooms_lifecycle,
        game_engine, content_import_security, player_hosted_rooms, voice_chat_policies  (8/8)
assertions: 129 ok + 5 PASS = 134        (gate ≥ 130)
expected denials (ERROR lines): 31       (gate ≥ 25)
unexpected ERROR lines: 0
FAIL lines: 0
skip notices: 0
```

Includes the new rejoin regression block in `rooms_lifecycle.sql`:

```
ok a new authenticated user joins the room
ok the same user joining again reports joined
ok the existing membership is updated, not duplicated
ok the display name is updated on the existing row
ok room_id/user_id stay the same (composite key intact, no delete+insert)
ok the profile display name is updated too
ok pending members keep PENDING and one row on rejoin
ok another user joining leaves the existing membership untouched
ok non-members cannot read or modify another membership
ok PIN join, member rejoin and their display name still work
ok PIN failure rate limiting still blocks after 5 attempts
PASS membership rejoin uses the composite (room_id, user_id) key
```

### 10.2 SQL — Stage 2 (`run_detective.sh`, same database)

```
STAGE2_EXIT=0
suites: detective_case_packs, detective_hybrid, detective_room_307, detective_concurrency (4/4)
assertions: 14 ok + 16 PASS = 30         (gate ≥ 28)
concurrency evidence: 10/10 expected lines present
```

### 10.3 CI audit gates replicated locally

All 7 gates of the workflow's "Audit the logs" step pass:

```
expected denial errors: 31
stage1_assertions=134 stage2_assertions=30
AUDIT_STATUS=0
```

### 10.4 Frontend

```
vitest run   : 21 files, 148 tests, 0 failed        (11.3s)
tsc --noEmit : exit 0 (clean)
npm run build: exit 0  (dist/assets/index-*.js 921 kB — chunk-size warning only)
```

### 10.5 GitHub Actions — verified at the exact integration commit

| Field | Value |
| --- | --- |
| Workflow | `SQL tests (PostgreSQL 16)` (`.github/workflows/sql-tests.yml`) |
| Head SHA | **`b53e17470c6643b9563d15bd2485edca2e4806a9`** |
| Run | `46249842027` (run #2, attempt 1) |
| Event / branch | `push` / `phase-0.5/sql-harness-repair` |
| Status / conclusion | `completed` / **`success`** |
| Window | 09:56:30Z → 09:57:01Z |
| Job | `Migrations + SQL suites` — `success` |
| Steps | **14/14** `success`, including Stage 1, dblink preflight, Stage 2, log audit, redaction, artifact upload |

Prior run on the parent commit `beebcd4` (`46248576111`) **failed** (dblink could not authenticate inside the service container); `b53e174` is the fix and is green. `GITHUB_GET_COMMIT_STATUSES` returns no legacy statuses (Actions only) — expected.

### 10.6 Web + Android client compatibility

* Web: `src/rooms/api.ts:37` → `supabase.rpc('join_room', { p_code, p_pin, p_name })`. `JoinResult` union is exactly `joined | pending | rejected | not_found | closed | bad_pin | too_many_attempts`, which is precisely what `0040` returns.
* `src/pages/Join.tsx` navigates on `joined`/`pending`, maps the other five to messages, and reveals the PIN field on `bad_pin` — all reachable and verified over HTTP.
* `src/pages/Lobby.tsx` reads the roster through `loadRoomState` (`room_members`), which the RLS check in §7 covers.
* **Android:** no `join_room`, no `supabase`, no RPC in `android/`; `MainActivity` is a `BridgeActivity` (Capacitor) that only clamps system font zoom. The APK executes the same web bundle, so the RPC contract is shared. Android was **not** built or installed here.

---

## 11. Recommended merge sequence

Nothing below has been executed. This is the proposal awaiting explicit approval.

**Step 1 — merge Phase 0.5 into `main` (fast-forward, no conflicts).**
`main` (`7f1e472`) is an ancestor of `b53e174`, so this is a clean fast-forward of 4 commits / 6 files. It adds the rejoin migration, the strengthened suites and the SQL CI gate. No production impact by itself.

**Step 2 — keep `overhaul/security-increment-1` as-is.**
It is identical to `main`; after Step 1 it will simply be 4 commits behind. Re-point or retire it later, on the owner's instruction.

**Step 3 — leave `fix/admin-dashboard-apk-routing` unmerged.**
Its intent is already on `main` (`94366cb`), it conflicts in `src/lib/appVariant.ts`, and merging it would send player/web traffic to `/join` instead of the Friends Zone home. Preserve the branch for history.

**Step 4 — deployment approval for `0040` (separate, explicit).**
This is a live production defect (F1). `0040` should be deployed **alone, first**, because it is independent of `0035–0039` and fixes a user-facing failure. Rollback is a one-statement forward-fix (re-apply `0032`), since signatures and grants are unchanged.

**Step 5 — deployment approval for `0035–0039` (separate, explicit).**
Apply in number order. **`0036` and `0037` must be applied in the same batch** (F2). `0037` is intentionally non-idempotent; use the migration runner, never a re-run. Expect `0035` to broaden the case-asset upload policy from SUPER_ADMIN-only to `story.manage`.

**Step 6 — after approval, verify in production (read-only).**
Re-run the §5 probes: `join_room` as a returning member, the TRUNCATE posture (0/86), `apply_score` ACL, and the `detective_submissions_session_question_user_key` constraint.

---

## 12. What was NOT done (by design)

* No production migration applied; no production query issued.
* No deploy, no push, no merge, no force-push, no branch deleted.
* Android APK not built (no Android SDK in this environment).
* Android/web UI not click-tested; compatibility was verified at the RPC/contract and route level.
* Working files are untracked under `.verify-tools/` (PostgreSQL cluster, PostgREST binary, logs, scripts) and the verification branch `phase-0.6/integration-verify` was created at `b53e174`. Neither is pushed.

## 13. Reproducing this report

```sh
# SQL stages (PostgreSQL 16, no root required)
sh supabase/tests/run_all.sh ci_test
sh supabase/tests/run_detective.sh ci_test

# frontend
npx vitest run && npx tsc --noEmit && npm run build

# HTTP matrix (PostgREST on 127.0.0.1:3999, JWT secret in .verify-tools/postgrest.env)
node .verify-tools/http_tests.mjs
```

Artifacts kept in this workspace: `.verify-tools/logs/stage1.log`, `stage2.log`, `http.log`, `postgrest.log`; scripts `audit.sh`, `http_setup.sql`, `http_tests.mjs`, `prod_sim_seed.sql`, `prod_sim_call.sql`.
