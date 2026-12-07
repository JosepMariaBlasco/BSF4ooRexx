# The nightly sync from Subversion

BSF4ooRexx is developed in its Subversion repository on SourceForge
(<https://svn.code.sf.net/p/bsf4oorexx/code>, `branches/850`). That
repository is the reference. This Git repository follows it: every night,
the commits made in SVN since the night before arrive in `main`, with no one
doing anything.

Agreed between Rony G. Flatscher and Josep Maria Blasco on 6/12/2026, so
that no SVN update is ever missing on the GitHub side, and so that builds
and tests can be automated on top of it.

## What happens every night

At 03:23 UTC, GitHub Actions runs
[`.github/workflows/svn-sync.yml`](../.github/workflows/svn-sync.yml), which
runs [`scripts/svn-sync.sh`](../scripts/svn-sync.sh):

1. It looks for the last SVN revision that `main` already has, and asks
   SourceForge for the newest revision of `branches/850`. **If they are the
   same, it stops: nothing to do.**
2. It fetches the new revisions with `git svn`. Each one becomes a Git
   commit with the SVN author (`orexx` is written "Rony G. Flatscher
   <orexx@users.sourceforge.net>"), the SVN date, the SVN message, and a
   last line `git-svn-id: ...branches/850@<revision> ...`, exactly like the
   commits imported before.
3. It checks that the files of the newest fetched revision are the same,
   file for file, as `svn export --ignore-keywords` of that revision.
4. It **merges** them into `main` with a merge commit named
   "Merge SVN branches/850 r*N*-r*M* (dates)", which lists the revisions.
   Nothing is rebased or replayed: the SVN commits keep their identity, and
   the commits made in this repository stay where they are.
5. It checks again: every file that exists in SVN must now be, in `main`,
   exactly as it is in SVN.
6. It regenerates `docs/inventory-tables.md` (those tables carry line
   numbers of `BSF4ooRexx.cc` and of the Java sources, so they change with
   almost every commit), pushes, and starts the CI on the result.

The run's page on GitHub (*Actions*, *SVN sync*) shows a summary: nothing
new, or the list of revisions merged.

## The check, in case a night is skipped

GitHub does not guarantee its scheduled jobs: a night can be skipped, and
nothing says so (on 7/12/2026, the first night, no run was created). So the
sync does not depend on the schedule alone:

- `scripts/svn-sync.sh --check` only compares the last SVN revision in the
  branch with the newest one in SVN. It changes nothing, takes a few
  seconds, needs only `subversion`, and ends with status 0 (up to date) or
  2 (behind):

  ```
  == main has SVN branches/850 up to r1133 (77c43d0)
  == SVN branches/850 is at r1135
  == behind: r1134 to r1135 are not in main
  ```

- **Every run of the CI** does that check on `main` (the job "main up to
  date with SVN" of [`ci.yml`](../.github/workflows/ci.yml)), whatever
  branch was pushed. If `main` is behind, it starts the sync, which merges,
  pushes and starts the CI again on the result. The job only warns; it
  never fails the CI. If the issue "SVN sync needs a hand" is open, it does
  not start the sync again: that one is waiting for a person.
- Every working session does the same check when it starts, and starts the
  sync by hand if needed.

Decided by Josep Maria Blasco on 7/12/2026: almost free in most cases, at
the price of a short wait when there is something to merge.

## What this repository adds, and what it never touches

On top of the SVN tree, `main` has only these, none of which exists in SVN:
`.github/` (the CI and this sync), `scripts/` (the Linux build, the test
runner, the sync), `docs/` (notes, the test baseline, the inventory),
`CLAUDE.md` and `.gitignore`. **No file that comes from SVN is ever changed
in `main`.** Step 5 enforces it: if a commit made here had changed one, the
sync stops instead of merging.

The branch `additions` (new tests proposed for BSF4ooRexx) is not part of
the sync. `main` is merged into it by hand.

## When the sync cannot do its work

It never resolves a conflict and never guesses. If the merge has a conflict,
or one of the two checks fails, **nothing is pushed**, `main` stays as it
was, and the workflow opens an issue named **"SVN sync needs a hand"** that
says what happened and in which files (or adds a comment to that issue if it
is already open). It will stop at the same place every night until someone
does the merge by hand.

The same issue is used if the inventory tables cannot be regenerated (the
merge is pushed anyway: the SVN commits come first), or if the job fails for
another reason, such as SourceForge not answering. In that last case there
is usually nothing to do: the next night's run brings everything.

## Doing it by hand

On Ubuntu, in a clone of this repository:

```sh
sudo apt-get install git-svn subversion
git checkout main && git pull
scripts/svn-sync.sh          # fetches, checks, merges; pushes nothing
git push origin main         # if it merged and all is well
```

The script prints what it does, leaves a summary in `build/svn-sync/`, and
ends with status 0 (merged, or nothing new), 3 (a conflict) or 4 (a check
failed); in the last two cases it leaves the branch as it was.

To start the nightly job without waiting for the night: *Actions*, *SVN
sync*, *Run workflow*. The form has a field for the branch, `main` by
default. It is there to rehearse the job on a throwaway branch, as was done
before enabling it (6/12/2026: a branch cut before r1132 got r1132 and r1133
with the same commits as `main`, the tables were regenerated, and the CI
passed).

## Good to know

- GitHub runs scheduled jobs when it has machines free: the job can start
  some minutes late, and once in a while a night is skipped. The next run
  brings everything that is pending, however many revisions, and the check
  above starts one at the next push.
- GitHub disables the scheduled jobs of a public repository after 60 days
  without any activity in it (a commit by Rony that the job merges is
  activity). So that it does not happen in a quiet period, every run of the
  job enables its own workflow again through GitHub's API, which starts the
  60 days anew. Should it be disabled all the same, it is enabled again
  from its page in *Actions*; GitHub's warning email does not always
  arrive.
- A push made by a workflow does not start other workflows, which is why
  this one starts the CI itself.
- Only `branches/850` is followed. The other SVN branches and the tags were
  imported once, on 20/10/2026, and have not moved since.
