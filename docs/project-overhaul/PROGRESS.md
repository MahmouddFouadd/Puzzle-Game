# OVERHAUL PROGRESS — persistent checkpoint

**Branch:** `freebuff/6d6e50c4b44bec44416cd770` · **Last verified checkpoint:** 2026-11-28 22:15 UTC
**Rule:** resume from the first unchecked item; re-run its verification before moving on.

## Verified green (do not redo)

- [x] Baseline: `tsc --noEmit` 0, `vitest run` 148/148 pass, `vite build` 0, route smoke 200s.
- [x] Production read-only reconnaissance (schema, grants, RLS, functions, content counts).
- [x] `0035`–`0039` written and reviewed against verbatim production definitions.
- [x] Detective player UI for the five previously unimplemented answer types; typecheck/tests/build still green.

## Next actions, in order

1. [ ] **Validate `0035`–`0039` on a real Postgres.** Needs a Postgres 15+ binary (this sandbox has none and
   no root). Command once available:
   `initdb -D /tmp/pg && pg_ctl -D /tmp/pg -o "-p 55432" start && for f in supabase/migrations/000*.sql; do psql -p 55432 -f "$f" || break; done`
   (the Detective migrations need the stub `auth`/`storage` schemas from `supabase/tests/stub_supabase_schemas.sql`).
2. [ ] **Verify Story Puzzle completeness** (the earlier query used a non-existent column):
   ```sql
   select s.id, s.title, s.status,
          count(distinct si.id) as images,
          count(distinct q.id) as questions,
          count(distinct q.id) filter (where q.published) as published_questions,
          count(distinct si.id) filter (where coalesce(si.piece_count,0) = 0) as images_without_pieces
   from public.stories s
   left join public.story_images si on si.story_id = s.id
   left join public.questions q on q.story_id = s.id
   group by 1,2,3 order by s.status, s.title;
   ```
3. [ ] **Detective asset per-row audit** (zoom images, lab reports, suspect portraits):
   ```sql
   select count(*) filter (where coalesce(zoom_image_path,'') = '') as evidence_without_zoom,
          count(*) filter (where coalesce(public_title_ar,'') = '') as evidence_without_ar
   from public.detective_evidence;
   select count(*) filter (where coalesce(report,'{}'::jsonb) = '{}'::jsonb) as lab_without_report
   from public.detective_lab_procedures;
   ```
4. [ ] **Bakasa expansion**: add `bakasa_words.difficulty smallint` (1–3) + bulk-import RPC + CSV UI;
   author curated batches (target 3,000 AR / 1,500 EN, dedup + profanity filter + `active` gate).
5. [ ] **Detective Studio**: readiness validation screen (scenes>0, evidence>0, answers present, timeline>0,
   verdict criteria complete, cover present), pack import/export wired to `scripts/detective-pack-lib.mjs`,
   full-case preview reusing `DetectiveSession` components in a "staff preview" mode.
6. [ ] **Content repair**: File Number 09 timeline; decide fate of 3 empty drafts and the duplicate Room 307 v1;
   complete or archive "The Midnight Blueprint".
7. [ ] **Tests**: install Playwright + ESLint; add RLS/authorization SQL tests for `apply_score` (10 cases in
   `PHASE0_2_APPLY_SCORE_SECURITY_PLAN.md` §7) and the answer-race test in `0036`.
8. [ ] **Performance**: split the 921 kB entry chunk (route-level `lazy()`), measure before/after.
9. [ ] **Deployment**: only after 1–2 pass and a backup/rollback path is verified. See `DEPLOYMENT_REPORT.md`.
10. [ ] **Android**: release signing keystore is **not** in the repo (correct); building release APKs needs the
    owner's keystore + `key.properties`, which must never be committed.

## Known open questions for the owner

- Is `detective.manage` intended to become a real permission (instead of aligning the bucket policy to
  `story.manage`, as `0035` does)?
- Should Room 307 v1 be archived in favour of "Version 2"?
- Word-library sourcing: curated by a human editor, or generated in reviewed batches?
