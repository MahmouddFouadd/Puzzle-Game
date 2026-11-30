#!/bin/sh
# Audits every image path referenced by Detective Mode against the repository and
# the live site, then writes a machine-readable manifest.
#
# Input:  backups/image_index.tsv  (kind<TAB>slug<TAB>status<TAB>path<TAB>suspect_id<TAB>name)
#         produced by a read-only export of detective_cases / detective_scenes /
#         detective_evidence / detective_suspects.
# Output: reports/detective_image_manifest.json
#
# Usage:  sh scripts/audit_detective_images.sh [base-url]
#         default base-url: https://puzzle-game-652.pages.dev
set -e
BASE=${1:-https://puzzle-game-652.pages.dev}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
INDEX="$ROOT/backups/image_index.tsv"
OUT="$ROOT/reports/detective_image_manifest.json"
TMP=$(mktemp)

cd "$ROOT"
while IFS='	' read -r kind slug status path suspect_id name; do
  [ -n "$kind" ] || continue
  if [ -z "$path" ]; then
    printf '%s\t%s\t%s\t\t%s\t%s\tno_path\t\t0\t\t0\n' "$kind" "$slug" "$status" "$suspect_id" "$name" >> "$TMP"
    continue
  fi
  rel=$(printf '%s' "$path" | sed 's#^/##')
  if [ -f "public/$rel" ]; then local_bytes=$(wc -c < "public/$rel" | tr -d ' '); else local_bytes=missing; fi
  meta=$(curl -sS -o /dev/null -w '%{http_code}|%{content_type}|%{size_download}' -- "$BASE/$rel")
  code=$(printf '%s' "$meta" | cut -d'|' -f1)
  ctype=$(printf '%s' "$meta" | cut -d'|' -f2)
  bytes=$(printf '%s' "$meta" | cut -d'|' -f3)
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$kind" "$slug" "$status" "$path" "$suspect_id" "$name" "$code" "$ctype" "$local_bytes" "$rel" "$bytes" >> "$TMP"
done < "$INDEX"

# referenced files, for the orphan check
awk -F'\t' 'length($10) { print $10 }' "$TMP" | sort -u > "$TMP.ref"
find public/media/detective public/demo/detective -type f 2>/dev/null \
  | sed 's#^public/##' | sort -u > "$TMP.all"
comm -13 "$TMP.ref" "$TMP.all" > "$TMP.orphans"

node - "$TMP" "$TMP.orphans" "$BASE" "$OUT" <<'NODE'
const fs = require('fs');
const [rowsFile, orphanFile, base, out] = process.argv.slice(2);
const rows = fs.readFileSync(rowsFile, 'utf8').trim().split('\n').filter(Boolean).map((line) => {
  const [kind, slug, status, path, suspectId, name, code, ctype, localBytes, rel, bytes] = line.split('\t');
  return {
    kind,
    case_slug: slug,
    case_status: status,
    suspect_id: suspectId || null,
    suspect_name: name || null,
    database_path: path || null,
    repository_path: rel ? `public/${rel}` : null,
    local_bytes: localBytes === 'missing' ? null : Number(localBytes || 0),
    local_file_present: localBytes !== 'missing' && localBytes !== '' && Number(localBytes) > 0,
    http_status: /^\d+$/.test(code) ? Number(code) : null,
    content_type: ctype || null,
    http_bytes: Number(bytes || 0),
  };
});
const orphans = fs.readFileSync(orphanFile, 'utf8').trim().split('\n').filter(Boolean);
const byKind = (k) => rows.filter((r) => r.kind === k);
const ok = (r) => r.http_status === 200 && r.local_file_present && /^image\//.test(r.content_type || '');
const summary = {
  generated_for: base,
  total_references: rows.length,
  suspects: byKind('suspect').length,
  covers: byKind('cover').length,
  scenes: byKind('scene').length,
  evidence_closeups: byKind('evidence').length,
  suspects_by_status: byKind('suspect').reduce((a, r) => ((a[r.case_status] = (a[r.case_status] || 0) + 1), a), {}),
  verified_ok: rows.filter(ok).length,
  failures: rows.filter((r) => !ok(r)).map((r) => ({
    kind: r.kind, case_slug: r.case_slug, path: r.database_path,
    http_status: r.http_status, content_type: r.content_type, local_file_present: r.local_file_present,
  })),
  distinct_repository_files: new Set(rows.map((r) => r.repository_path).filter(Boolean)).size,
  orphaned_files: orphans.map((p) => `public/${p}`),
  orphaned_count: orphans.length,
};
fs.writeFileSync(out, JSON.stringify({ summary, images: rows }, null, 2) + '\n');
console.log(JSON.stringify(summary, null, 2));
NODE

rm -f "$TMP" "$TMP.ref" "$TMP.all" "$TMP.orphans"
