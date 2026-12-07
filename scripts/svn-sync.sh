#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/svn-sync.sh -- bring the new commits of BSF4ooRexx's Subversion
# repository (SourceForge, branches/850) into the branch checked out here
# (main), as a merge.
#
# SourceForge's SVN is the reference: Rony G. Flatscher works there. This
# repository follows it. The script only works in the local clone: it never
# pushes and never opens an issue (.github/workflows/svn-sync.yml does that,
# every night; docs/svn-sync.md explains the whole thing).
#
# Usage:  scripts/svn-sync.sh            (in a clean checkout of main)
#         scripts/svn-sync.sh --check    (anywhere: only steps 1 and 2)
#
# --check only compares: it says which SVN revision the branch has and which
# one is the newest in SVN, and changes nothing (no fetch, no merge, no files
# written). It takes a few seconds and needs only subversion. The CI runs it
# on every push and starts the sync if main is behind; so does every working
# session when it starts.
#
# What it does:
#   1. finds the last SVN revision already in this branch (the highest
#      "git-svn-id: .../branches/850@N" among its commits);
#   2. asks SourceForge for the newest revision of branches/850; if it is N,
#      there is nothing to do;
#   3. fetches the revisions after N with "git svn fetch", on top of the
#      commit of N: each one becomes a commit with its author, its date, its
#      message and its git-svn-id line, exactly as the ones imported before;
#   4. checks that the tree of the newest one is the same, file for file, as
#      "svn export --ignore-keywords" of that revision;
#   5. merges them into the branch (a merge commit: nothing is rebased or
#      replayed, and the commits of this repository stay where they are);
#   6. checks that every file of the SVN tree is now, in the branch, exactly
#      as in SVN.
#
# It never resolves a conflict: if the merge has one, or a check fails, the
# branch is left as it was and the reason is written to
# build/svn-sync/report.md.
#
# Exit status: 0  done (merged, or nothing new; --check: up to date)
#              2  --check only: SVN has revisions that the branch has not
#              3  the merge had conflicts          (nothing changed)
#              4  a check against SVN failed       (nothing changed)
#              1  anything else (SourceForge not answering, a shallow clone...)
#
# Output: build/svn-sync/result.env with NEW=yes|no, FROM, TO (revisions),
#         RANGE ("r1132-r1133") and, under GitHub Actions, the same values as
#         outputs of the step. build/svn-sync/summary.md: what was merged.
#
# Needs:  git-svn and subversion (apt-get install git-svn subversion);
#         --check, only subversion.
# -----------------------------------------------------------------------------
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
SVN_URL="${SVN_URL:-https://svn.code.sf.net/p/bsf4oorexx/code/branches/850}"
OUT="$ROOT/build/svn-sync"
REPORT="$OUT/report.md"
SUMMARY="$OUT/summary.md"
CHECK=no
case "${1:-}" in
  '')      ;;
  --check) CHECK=yes ;;
  *)       echo "usage: scripts/svn-sync.sh [--check]" >&2; exit 1 ;;
esac
[ "$CHECK" = yes ] || { rm -rf "$OUT"; mkdir -p "$OUT"; }

say()  { echo "== $*"; }
result() {   # result NEW [FROM TO]
  { echo "NEW=$1"; echo "FROM=${2:-}"; echo "TO=${3:-}"
    if [ -n "${2:-}" ]; then
      if [ "$2" = "$3" ]; then echo "RANGE=r$2"; else echo "RANGE=r$2-r$3"; fi
    else echo "RANGE="; fi
  } > "$OUT/result.env"
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    tr 'A-Z' 'a-z' < "$OUT/result.env" >> "$GITHUB_OUTPUT"
  fi
}
fail() {     # fail STATUS TITLE: the report's body comes on standard input
  local status="$1"; shift
  { echo "### $*"; echo; cat; } > "$REPORT"
  echo; cat "$REPORT"
  exit "$status"
}
# SourceForge now and then refuses a connection: try up to five times.
svn_try() {
  local n=1
  until "$@"; do
    [ "$n" -lt 5 ] || { echo "   failed after $n attempts: $*" >&2; return 1; }
    echo "   attempt $n failed, trying again in $((n * 10)) s" >&2
    sleep $((n * 10)); n=$((n + 1))
  done
}

# ------------------------------------------------------------ preconditions
BRANCH="$(git rev-parse --abbrev-ref HEAD)"
[ "$CHECK" = yes ] || [ -z "$(git status --porcelain --untracked-files=no)" ] \
  || { echo "the working tree has changes: commit or stash them first" >&2; exit 1; }
[ "$(git rev-parse --is-shallow-repository)" = false ] \
  || echo "   note: a shallow clone; the last SVN commit must be within its history" >&2

# -------------------------------------------- 1. the last revision we have
# The newest SVN commits are near the top of the log; 200 are plenty.
LAST="$(git log -200 --format=%H --grep='^git-svn-id: .*/branches/850@[0-9]* ' HEAD \
        | while read -r h; do
            r="$(git show -s --format=%b "$h" | sed -n 's|^git-svn-id: .*/branches/850@\([0-9][0-9]*\) .*|\1|p' | tail -1)"
            [ -z "$r" ] || echo "$r $h"
          done | sort -n | tail -1)"
[ -n "$LAST" ] || { echo "no commit with a git-svn-id of branches/850 in $BRANCH" >&2; exit 1; }
HAVE="${LAST%% *}"; HAVE_COMMIT="${LAST##* }"
say "$BRANCH has SVN branches/850 up to r$HAVE ($(git rev-parse --short "$HAVE_COMMIT"))"

# ------------------------------------------------ 2. the newest one in SVN
NEWEST="$(svn_try svn info --show-item last-changed-revision "$SVN_URL")"
case "$NEWEST" in ''|*[!0-9]*) echo "SourceForge did not give a revision: \"$NEWEST\"" >&2; exit 1 ;; esac
say "SVN branches/850 is at r$NEWEST"
if [ "$CHECK" = yes ]; then
  if [ "$NEWEST" -le "$HAVE" ]; then say "up to date"; exit 0; fi
  say "behind: r$((HAVE + 1)) to r$NEWEST are not in $BRANCH"
  exit 2
fi
if [ "$NEWEST" -le "$HAVE" ]; then
  say "nothing new"
  echo "Nothing new: SVN \`branches/850\` is at r$NEWEST, and so is \`$BRANCH\`." > "$SUMMARY"
  result no
  exit 0
fi
FIRST=$((HAVE + 1))
svn_try svn log -r "$FIRST:$NEWEST" "$SVN_URL" > "$OUT/svn-log.txt"
# "r1132 | orexx | 2026-11-17 15:01:40 +0100 (...) | 1 line", a blank line,
# the message: one line per revision, "r1132 (2026-11-17, orexx): first line"
awk '/^r[0-9]+ \| / { split($0, f, " \\| "); rev = f[1]; who = f[2]; split(f[3], d, " ");
                      getline; getline; printf "%s (%s, %s): %s\n", rev, d[1], who, $0 }' \
    "$OUT/svn-log.txt" > "$OUT/revisions.txt"
[ -s "$OUT/revisions.txt" ] || { echo "no revisions in svn log -r $FIRST:$NEWEST" >&2; exit 1; }
FROM="$(head -1 "$OUT/revisions.txt" | sed 's/^r\([0-9]*\).*/\1/')"
TO="$(tail -1 "$OUT/revisions.txt" | sed 's/^r\([0-9]*\).*/\1/')"
if [ "$FROM" = "$TO" ]; then RANGE="r$FROM"; else RANGE="r$FROM-r$TO"; fi
say "new: $RANGE"; sed 's/^/   /' "$OUT/revisions.txt"

# ------------------------------------------------------- 3. git svn fetch
# SVN user names become "Name <user@users.sourceforge.net>", as in the
# commits imported before; a name not listed here gets its user name.
cat > "$OUT/authors.txt" <<'EOF'
orexx = Rony G. Flatscher <orexx@users.sourceforge.net>
rexxcoder = rexxcoder <rexxcoder@users.sourceforge.net>
EOF
cat > "$OUT/author.sh" <<'EOF'
#!/bin/sh
echo "$1 <$1@users.sourceforge.net>"
EOF
chmod +x "$OUT/author.sh"
[ "$(git config --get svn-remote.svn.url || true)" = "$SVN_URL" ] || git svn init "$SVN_URL" > /dev/null
# Start from the commit of r$HAVE whatever an earlier run left behind:
# git svn rebuilds its revision map from the git-svn-id lines.
rm -rf "$(git rev-parse --git-common-dir)/svn"
git update-ref refs/remotes/git-svn "$HAVE_COMMIT"
svn_try git svn fetch --quiet --authors-file="$OUT/authors.txt" --authors-prog="$OUT/author.sh" \
        -r "$FIRST:$NEWEST" > "$OUT/git-svn-fetch.log" 2>&1 \
  || { cat "$OUT/git-svn-fetch.log"; echo "git svn fetch failed" >&2; exit 1; }
TIP="$(git rev-parse refs/remotes/git-svn)"
[ "$TIP" != "$HAVE_COMMIT" ] || { cat "$OUT/git-svn-fetch.log"; echo "git svn fetch brought nothing" >&2; exit 1; }
COUNT="$(git rev-list --count "$HAVE_COMMIT..$TIP")"
if [ "$(git merge-base "$HAVE_COMMIT" "$TIP")" != "$HAVE_COMMIT" ] \
   || [ "$COUNT" != "$(wc -l < "$OUT/revisions.txt")" ]; then
  fail 4 "The commits fetched from SVN are not $RANGE on top of r$HAVE" <<EOF
\`git svn fetch -r $FIRST:$NEWEST\` gave $COUNT commit(s) from $(git rev-parse --short "$HAVE_COMMIT") (r$HAVE) to
$(git rev-parse --short "$TIP"); SVN's log has $(wc -l < "$OUT/revisions.txt") revision(s). Nothing was merged.
EOF
fi

# ----------------------------- 4. the fetched tree is what SVN has (r$TO)
say "comparing with svn export --ignore-keywords -r $TO"
svn_try svn export -q --force --ignore-keywords -r "$TO" "$SVN_URL" "$OUT/export"
find "$OUT/export" -depth -type d -empty -delete        # git keeps no empty directories
mkdir "$OUT/tip"; git archive "$TIP" | tar -x -C "$OUT/tip"
if ! diff -r --brief "$OUT/export" "$OUT/tip" > "$OUT/diff-tip.txt" 2>&1; then
  fail 4 "The commit fetched for r$TO is not what SVN has" <<EOF
The tree of $(git rev-parse --short "$TIP") (r$TO, fetched with \`git svn\`) differs from
\`svn export --ignore-keywords -r $TO\`. Nothing was merged.

\`\`\`
$(sed "s|$OUT/||g" "$OUT/diff-tip.txt" | head -40)
\`\`\`
EOF
fi
FILES="$(find "$OUT/export" -type f | wc -l)"

# ------------------------------------------------------------- 5. the merge
BEFORE="$(git rev-parse HEAD)"
D1="$(head -1 "$OUT/revisions.txt" | sed 's/^r[0-9]* (\([0-9-]*\),.*/\1/')"
D2="$(tail -1 "$OUT/revisions.txt" | sed 's/^r[0-9]* (\([0-9-]*\),.*/\1/')"
if [ "$D1" = "$D2" ]; then DATES="$D1"; else DATES="$D1 to $D2"; fi
{ echo "Merge SVN branches/850 $RANGE ($DATES)"; echo
  cat "$OUT/revisions.txt"; echo
  echo "Fetched with git svn on top of r$HAVE ($(git rev-parse --short "$HAVE_COMMIT")) by scripts/svn-sync.sh."
  echo "The tree of r$TO ($(git rev-parse --short "$TIP")) is the same as"
  echo "svn export --ignore-keywords -r $TO, file for file ($FILES files)."
} > "$OUT/merge-message.txt"
if ! git merge --no-ff -F "$OUT/merge-message.txt" refs/remotes/git-svn > "$OUT/merge.log" 2>&1; then
  CONFLICTS="$(git diff --name-only --diff-filter=U)"
  git merge --abort 2> /dev/null || git reset -q --hard "$BEFORE"
  fail 3 "SVN $RANGE does not merge into \`$BRANCH\` by itself" <<EOF
Merging SVN \`branches/850\` $RANGE into \`$BRANCH\` gives a conflict, because a commit of this
repository changed the same lines of a file as one of these revisions. The sync
never resolves a conflict: nothing was merged and nothing was pushed, and it will
stop here every night until someone merges $RANGE by hand
(\`scripts/svn-sync.sh\` shows the conflict; docs/svn-sync.md says how).

Files in conflict:

\`\`\`
${CONFLICTS:-$(tail -20 "$OUT/merge.log")}
\`\`\`

The revisions:

\`\`\`
$(cat "$OUT/revisions.txt")
\`\`\`
EOF
fi

# ------------------------ 6. every file of SVN is, in the branch, as in SVN
mkdir "$OUT/merged"; git archive HEAD | tar -x -C "$OUT/merged"
diff -r --brief "$OUT/export" "$OUT/merged" 2>&1 | grep -v "^Only in $OUT/merged" > "$OUT/diff-merged.txt" || true
if [ -s "$OUT/diff-merged.txt" ]; then
  git reset -q --hard "$BEFORE"
  fail 4 "After merging $RANGE, \`$BRANCH\` would not have SVN's files as they are in SVN" <<EOF
The merge of SVN \`branches/850\` $RANGE into \`$BRANCH\` has no conflict, but these files would
differ from \`svn export --ignore-keywords -r $TO\`: a commit of this repository changed
a file that comes from SVN. Nothing was merged and nothing was pushed.

\`\`\`
$(sed "s|$OUT/||g" "$OUT/diff-merged.txt" | head -40)
\`\`\`
EOF
fi

say "merged $RANGE into $BRANCH: $(git rev-parse --short HEAD)"
{ echo "Merged SVN \`branches/850\` **$RANGE** into \`$BRANCH\` ($(git rev-parse --short HEAD)):"; echo
  sed 's/^/- /' "$OUT/revisions.txt"; echo
  echo "Every file of SVN r$TO is in \`$BRANCH\` exactly as in SVN ($FILES files compared)."
} > "$SUMMARY"
result yes "$FROM" "$TO"
