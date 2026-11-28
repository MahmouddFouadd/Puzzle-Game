# MASTER PROJECT AUDIT — MYSTO / Puzzle-Game

**Audience:** engineering + product.
**Date:** 2026-11-28 · **Repository HEAD:** `2a37726` · **Branch worked on:** `freebuff/6d6e50c4b44bec44416cd770`
**Production:** Supabase `zrbvgtqspekxrnnzegwh` (PostgreSQL 17.12.0.000, `eu-west-1`, `ACTIVE_HEALTHY`).
**Evidence rule:** every number below was read from the live database with the read-only role or produced by a
command whose output is in `TEST_RESULTS.md`. Anything not verified is labelled **NOT VERIFIED**.

---

## 1. Architecture as it actually is

| Layer | Reality |
| --- | --- |
| Frontend | Vite 5 + React 18 + TypeScript 5.5 + Tailwind 3. SPA with React Router 6. Bilingual AR/EN with RTL. |
| Data | Supabase Postgres: **86** relations in `public`, RLS enabled on **86/86**. All business logic in `SECURITY DEFINER` RPCs. |
| Realtime | Supabase Realtime channels (room state, Detective live sync, voice-chat signalling). |
| Storage | Private buckets `story-originals`, `story-pieces`; public `detective-case-assets` (created out-of-band, see §6). |
| Mobile | Capacitor 6 shell under `android/`; GitHub Actions builds **debug** APKs only. |
| Hosting | Static SPA (`public/_redirects`, `public/_headers`). No `wrangler.toml`/Pages config in the repo, no deploy workflow. |
| Modes | Story Puzzle (rooms/teams/decks), Detective Mode (sessions/scenes/evidence/lab/verdict), Bakasa (Arabic party game). |
| Admin | ~25 screens under `src/pages/admin/` including `DetectiveStudio`, `BakasaAdmin`, `ContentStudio`, `RoomControl`, `Reports`. |

Dependency direction is one-way and intact: **UI → RPC → tables**. Players never hold write grants on
gameplay tables (Stock Puzzle + Detective verified), so a UI bug cannot corrupt a score without a matching
RPC bug.

## 2. Verified baseline (this session)

| Check | Command | Result |
| --- | --- | --- |
| TypeScript | `npx tsc --noEmit` | **exit 0** |
| Unit/integration tests | `npx vitest run` | **21 files, 148 tests, all passed** |
| Production build | `npx vite build` | **exit 0**; main chunk 921 kB (gzip 277 kB), `exceljs` 938 kB lazy chunk |
| Route smoke | `vite preview` + `npm run check:routes` | **all checked routes returned 200**, exit 0 |
| ESLint | — | **not configured** (no dependency, no config) |
| Playwright/E2E | — | **not installed** |

## 3. Live content and data inventory

| Object | Count | Note |
| --- | --- | --- |
| `stories` | 19 | content completeness per story: **NOT VERIFIED** (see §7) |
| `questions` | 330 | Story Puzzle question bank |
| `story_images` | 43 | puzzle images |
| `bakasa_words` | **611** | the brief said "15"; the library is already 611 |
| `detective_cases` | 16 | 12 published, 1 archived, 3 empty drafts |
| `detective_evidence` | 136 | across published versions |
| `detective_questions` | 115 | across published versions |
| `detective_suspects` | 42 | |
| `rooms` | 10 | lifetime Story Puzzle rooms |
| `profiles` | 32 | |

### 3.1 Detective case readiness (published set)

| Case | Scenes | Evidence | Questions | Suspects | Hints | Timeline | Cover |
| --- | --- | --- | --- | --- | --- | --- | --- |
| File Number 09 | 2 | 9 | 10 | 4 | 5 | **0** | yes |
| The Blue Ring Heist | 3 | 9 | 9 | 3 | 3 | 7 | yes |
| The Clock That Stopped at 8:17 | 3 | 9 | 9 | 3 | 3 | 6 | yes |
| The Last Night in Room 307 | 4 | 12 | 9 | 3 | 3 | 5 | yes |
| The Last Night in Room 307 – Version 2 | 4 | 12 | 9 | 3 | 4 | 9 | yes |
| The Last Painting | 4 | 12 | 9 | 3 | 3 | 7 | yes |
| The Last Train Compartment | 4 | 12 | 9 | 3 | 3 | 3 | yes |
| The Missing 180 | 3 | 9 | 9 | 3 | 3 | 6 | yes |
| The Missing Trophy | 3 | 10 | 9 | 3 | 6 | 5 | yes |
| The Sealed Manor | 3 | 9 | 9 | 3 | 3 | 4 | yes |
| The Vanished Telegram | 3 | 9 | 9 | 3 | 3 | 4 | yes |
| The Vanishing Blue Moonflower Seed | 3 | 9 | 9 | 3 | 3 | 5 | yes |

Two cases are duplicates in content ("Room 307" and its "Version 2"), and **File Number 09 has no timeline
events**, which weakens its verdict/timeline grading. Empty drafts: "Test", "The Locked Room", "The Missing
Observatory Lens". Archived partial: "The Midnight Blueprint" (2 scenes / 3 evidence).

### 3.2 Detective question types actually authored (published versions)

| Type | Count | Graded correctly by the deployed RPC? |
| --- | --- | --- |
| `MULTIPLE_CHOICE` | 82 | yes |
| `TRUE_FALSE` | 13 | yes |
| `FINAL_CONCLUSION` | 8 | yes (option_id) |
| `EVIDENCE_RELATIONSHIP` | 6 | yes |
| `CONTRADICTION_IDENTIFICATION` | 2 | yes (authored with `option_id`) |
| `SUSPECT_SELECTION` | 1 | yes (authored with `option_id`) |
| `MULTIPLE_SELECT`, `EVENT_ORDERING`, `EVIDENCE_IDENTIFICATION`, `EVIDENCE_COMPARISON`, `CONFIDENCE`, `SHORT_TEXT` | **0** | were **not implemented** server-side (see §5) |

## 4. Critical defects

| ID | Defect | Evidence | Class |
| --- | --- | --- | --- |
| C1 | `apply_score` executable by every signed-in user, no authorization | `proacl = {postgres=X, authenticated=X}`, body has no `auth.uid()` guard; no recorded migration grants it | Critical |
| C2 | `0034` (if deployed as written) deletes production hotfix behaviours | Production bodies contain `requires_stage_key` / `discovery_points`; repo `0034` is pre-hotfix | Critical |
| C3 | Detective answer races double-score | reproduced on identical schema: 4 rows / +40 for one question | Critical |
| C4 | Discovery race double-scores | reproduced: 1 row, 2 events, +20 for a 10-point clue | Critical |
| C5 | Five question types had no server grading (free-text fallback ⇒ always wrong) | deployed `submit_detective_answer` branches | High |
| C6 | `detective.manage` permission does not exist; the case-asset upload policy requires it | `role_permissions` has 7 permissions, none named `detective.manage`; only SUPER_ADMIN (`*`) can upload | High |

## 5. What was implemented in this session

1. **`0036_detective_scoring_integrity.sql`** — rebased `0034` onto the **verbatim production bodies**
   (stage guards, per-evidence points, NULL guard, `{found:false,warm:false}`) plus session locks, the
   `23505`→`{duplicate:true}` handler, the `LINK_BONUS` guard, and **server-side grading for
   `MULTIPLE_SELECT`, `EVIDENCE_IDENTIFICATION`, `EVENT_ORDERING`, `EVIDENCE_COMPARISON`, `CONFIDENCE`**.
2. **`0037_detective_submissions_unique.sql`** — `UNIQUE (session_id, question_id, submitted_by)` with a
   fail-closed duplicate pre-check.
3. **`0038_apply_score_authorization.sql`** — revokes client EXECUTE and adds identity + team-captain-or-
   `game.control` authorization, amount bounds, and team existence checks.
4. **`0039_revoke_truncate_public.sql`** — schema-wide TRUNCATE revocation.
5. **`0035_detective_public_case_assets.sql`** — the recovered bucket, with the upload policy corrected from
   the non-existent `detective.manage` to `story.manage` (matching every other Detective studio policy).
6. **Frontend**: player UI for the five previously unimplemented answer types
   (`src/pages/DetectiveSession.tsx`): checkbox multi-select, ordered list with up/down, two-evidence
   comparison, four-way confidence, evidence multi-select.

## 6. Database / migration state

* `schema_migrations` has 31 rows; `0001`–`0011` have **no** row (pre-history), `0027`/`0028` have rows with
  empty `statements`, and **9** rows have no repository file.
* All 9 unrecorded migrations are **recoverable verbatim** from `supabase_migrations.schema_migrations.statements`
  — the drift is documented, not lost.
* Order anomaly: `0031` (2026-11-27 14:16:46) precedes `0029`/`0030` (17:00/17:01), which is why
  `detective_revoke_truncate_all` was re-run at 17:02. Harmless because the loop is dynamic.
* 48 non-Detective tables still grant `TRUNCATE` to `anon` **and** `authenticated`.
* Migration `0034` in the working tree was **not** deployed and must be superseded by `0036`.

## 7. Content and functional gaps

| Area | Gap | Severity |
| --- | --- | --- |
| Detective Studio | No in-app preview of a full investigation, no case readiness validation screen, no case-pack import/export **UI** (a pack library + SQL generator exist in `scripts/`) | High |
| Detective content | File Number 09 missing timeline; 3 empty drafts; 1 archived partial; duplicate Room 307 cases | Medium |
| Detective assets | All 12 published cases have covers; per-evidence zoom images, lab documents and fingerprint/DNA report images were **not audited per row** | NOT VERIFIED |
| Bakasa | 611 words (target ≥3,000 AR / ≥1,500 EN); **no `difficulty` column** on `bakasa_words`; admin has add-one-at-a-time only, no bulk import | High |
| Story Puzzle | 19 stories; per-story completeness (images/pieces/published questions/answers) not yet verified — my first query used a column that does not exist; the follow-up is listed in `PROGRESS.md` | NOT VERIFIED |
| Admin | `Placeholder.tsx` still routed for at least one section | Low |
| Platform | No ESLint, no E2E harness, no error monitoring; main JS chunk 921 kB | Medium |

## 8. Security posture summary

* RLS: 86/86 enabled, 0 forced. Detective player tables are SELECT-only for `authenticated`; 8 tables are
  RPC-only with no grants. **PASS.**
* `SECURITY DEFINER`: all 35 Detective functions pinned `search_path=public`; 0 unpinned in `public`. **PASS.**
* Answer keys: staff-only tables (`detective_evidence`, `detective_hints`, `detective_questions` answer keys)
  are not readable by players; the report RPC is the only reveal path. **PASS.**
* Score integrity: **fails** until `0038` is deployed (C1).
* Storage: `detective-case-assets` upload policy referenced a permission that does not exist (C6).

## 9. Prioritised roadmap

| # | Work | Blocked by |
| --- | --- | --- |
| 1 | Review + apply `0035`–`0039` (security + scoring + constraint) | backup/rollback verification + write access |
| 2 | Verify migrations on a disposable Postgres (`0001`→`0039` replay) | no Postgres server in this sandbox (no root) |
| 3 | Bakasa word library expansion + `difficulty` column + bulk import UI | content authoring capacity |
| 4 | Detective Studio completeness (preview, readiness validation, pack import/export UI) | — |
| 5 | Detective content repair (File 09 timeline, delete/complete drafts, de-duplicate Room 307) | content decision |
| 6 | Story Puzzle completeness audit + content fixes | — |
| 7 | E2E harness (Playwright) + RTL/mobile viewports | dependency install |
| 8 | Bundle splitting, ESLint, monitoring | — |
| 9 | Android release signing + tested APKs | keystore + SDK |

## 10. Honest scope statement

This session implemented the **security-critical database work** and the **missing question-type grading**
(server + player UI) and verified the frontend toolchain end to end. It did **not** deliver the 3,000-word
Arabic library, the missing Detective artwork, the Studio screens, Playwright suites, Android release builds,
or any production deployment. Those are blocked by, respectively, content-authoring volume, storage write
credentials, remaining implementation time, an uninstalled dependency, absent signing keys, and the absence
of a verified backup path plus write credentials. See `PROGRESS.md` for the exact resume point and
`DEPLOYMENT_REPORT.md` for the deployment blockers.
