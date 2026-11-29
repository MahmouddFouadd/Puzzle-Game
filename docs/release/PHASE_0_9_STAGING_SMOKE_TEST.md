# Staging Smoke Test — Manual Checklist

**Nothing in this document has been executed.** These are the manual checks that no automated suite can replace. Run them on the staging deployment described in `PHASE_0_9_STAGING_SETUP_GUIDE.md`.

**Session setup:** 1 super admin, 1 admin, 1 content editor, 2 players in one room (one of them a team captain), 1 outsider who never joins, 1 Android device. Two browser profiles minimum (one Arabic, one English).

Legend — **A** = already covered by an automated suite (recorded in `PHASE_0_9_TEST_EVIDENCE.md`); **M** = must be done by a human here.

---

## 1. Router, deep links and language (new in Phase 0.9)

| ID | Check | Steps | Expected | Type |
| --- | --- | --- | --- | --- |
| R1 | Deep link into a protected route | Open `/admin/stories/<id>` directly while signed out | Sent to `/login`, then back to the requested page after sign-in (guard intact) | M |
| R2 | Direct load of every route family | Paste `/`, `/play/<roomId>`, `/detective`, `/detective/case/<id>`, `/detective/join/CODE`, `/join/CODE`, `/admin/detective` | SPA fallback serves the app (no 404), correct screen renders | M |
| R3 | Unknown route | Open `/nonsense` | Redirects to the variant landing page, stays on-origin | M |
| R4 | Back/forward history | Navigate catalog → case → session, then press Back twice and Forward twice | History order preserved; `replace: true` transitions (login, room start) do not trap Back | M |
| R5 | Arabic RTL | Switch to AR on 4 screens (catalog, session, admin list, report) | Layout mirrors, text right-aligned, no clipped labels, numerals readable | M |
| R6 | English LTR | Switch back to EN | No residual RTL artifacts; dates/numbers sane | M |

## 2. Admin and RBAC

| ID | Check | Steps | Expected | Type |
| --- | --- | --- | --- | --- |
| R7 | Admin login | Sign in as super admin | Dashboard loads; no console errors | A (auth matrix) / M (UI) |
| R8 | RBAC — editor | Sign in as content editor, open `/admin/users` and `/admin/settings` | Denied (redirect or guard screen); no user data in the network response | M |
| R9 | RBAC — admin | Open `/admin/settings` (needs `*`) | Denied; `/admin/reports` (needs `report.view`) allowed | M |
| R10 | Story create → edit → publish → unpublish | Create a draft, add a question, publish, verify it appears for players, unpublish | Each transition persists; draft invisible to players; published story is joinable | M |

## 3. Detective Studio

| ID | Check | Steps | Expected | Type |
| --- | --- | --- | --- | --- |
| R11 | Case creation | Create a case, add stage, scene, evidence, five questions (one per structured type), publish | Validation errors block publish until complete; published case appears in the catalog | A (validation) / M (UI) |
| R12 | Case asset | Set a scene `image_path` to an existing public asset (the Studio has **no upload UI** — see report F-14), save, open the case as a player | Image renders for an anonymous visitor; the path is not editable by players | M |
| R13 | Publish guards | Attempt to publish a case with no solution / no questions | Refused with a readable message | A (validation) |

## 4. Player flow

| ID | Check | Steps | Expected | Type |
| --- | --- | --- | --- | --- |
| R14 | Join | Player 1 joins a room by code with name + PIN | Joins once; visible to the other member | A (SQL/HTTP) / M (UI) |
| R15 | Rejoin | Player 1 leaves the tab, rejoins with the same name + PIN | **No duplicate member row**, `joined_at` preserved, score preserved — this is `0040`'s fix | A (SQL) / M (UI) |
| R16 | Team + captain | Player 1 creates a team; Player 2 tries to rename it | Player 1 succeeds; Player 2 refused | A (SQL) / M (UI) |
| R17 | Outsider isolation | Outsider opens the room URL directly | Refused; no room payload leaks in the response | A (SQL/HTTP) |
| R18 | Evidence discovery | Inspect a scene, discover a clue | Clue appears for the whole team; undiscovered clues absent from the payload | A (SQL) / M (UI) |
| R19 | Hidden content | Open DevTools, inspect the investigation and question payloads | No `answer_key`, no `admin_explanation`, no hidden evidence fields | A (SQL) / M (UI) |
| R20 | **All five question types** | Answer MULTIPLE_SELECT, EVIDENCE_IDENTIFICATION, EVENT_ORDERING (drag to order), EVIDENCE_COMPARISON, CONFIDENCE — first correctly, then wrongly on a second session | Correct → +points, wrong → authored penalty. **`EVENT_ORDERING` must not error** (this is the `0036` fix) | A (SQL, all five) / M (UI) |
| R21 | Hint | Request hints until the limit, then immediately again | Level order respected, cooldown enforced, limit enforced, points deducted once | A (SQL) / M (UI) |
| R22 | Duplicate submit | Double-tap the submit button on one answer | One submission, one score change, second tap shows the same result | A (SQL) / M (UI) |

## 5. Realtime

| ID | Check | Steps | Expected | Type |
| --- | --- | --- | --- | --- |
| R23 | Board sync | Player 1 answers while Player 2 watches the board | Player 2 updates without refresh; scores match | M |
| R24 | Topic isolation | Outsider's browser attempts to subscribe to the session topic | No events received | A (SQL policy) / M (live) |
| R25 | Voice (if enabled) | Two members join voice | Audio connects; a non-member cannot | M |

## 6. Responsive and Android

| ID | Check | Steps | Expected | Type |
| --- | --- | --- | --- | --- |
| R26 | Mobile web | 360×640, 390×844, 768×1024 | No horizontal scroll; tap targets ≥ 44 px; modals usable | M |
| R27 | Android install | Install the staging debug APK | Installs, launches, no cleartext/mixed-content error | M |
| R28 | Android login + navigation | Sign in, open a room, play a stage, background/foreground | Session survives backgrounding; bundled assets load | M |
| R29 | Android ↔ web parity | Same account on APK and browser in one room | Same state; no duplicate member rows | M |

---

## Result recording

For each row: `PASS` / `FAIL` / `BLOCKED (reason)` / `NOT RUN`, with the environment (staging URL, build SHA, date, tester) and, for a failure, the exact error and console output.

A single `FAIL` in R10, R18–R22, R24 or R28 blocks promotion from staging to production.

| Field | Value |
| --- | --- |
| Staging build SHA | |
| Deployed at | |
| Tester(s) | |
| Failures | |
| Sign-off | |
