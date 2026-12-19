# Lab 09 — Rewriting History

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](09-rewriting-history.md) · [Course home](../README.md) · [Next module →](10-advanced-merging.md)

> **Goal:** amend, rebase through a conflict, squash a deliberately messy branch into reviewable commits with `rebase -i` and `--autosquash`, split a commit, recover a botched rewrite, and force-push with a lease — while your protected forge demonstrates the Golden Rule's enforcement.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — Amend](#part-1--amend)
- [Part 2 — Rebase across divergence (with a conflict)](#part-2--rebase-across-divergence-with-a-conflict)
- [Part 3 — Interactive rebase: from shame to PR-ready](#part-3--interactive-rebase-from-shame-to-pr-ready)
- [Part 4 — `--fixup` and `--autosquash`: the professional loop](#part-4----fixup-and---autosquash-the-professional-loop)
- [Part 5 — Botch a rewrite, recover](#part-5--botch-a-rewrite-recover)
- [Part 6 — Force-push etiquette (both platforms)](#part-6--force-push-etiquette-both-platforms)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–08 done. Set your editor for the todo lists if you haven't: `git config --global core.editor "nano"` (or your choice).


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — Amend

```bash
cd ~/git-course-labs
mkdir rewrite-lab && cd rewrite-lab && git init
echo "v1" > app.txt && git add . && git commit -m "Inital comit"   # typos intended
```

1. Fix the message:

   ```bash
   git log --oneline               # note the hash
   git commit --amend -m "Initial commit"
   git log --oneline               # NEW hash — replaced, not edited
   ```

2. Fix forgotten content, keep the message:

   ```bash
   echo "config: default" > settings.txt
   git add settings.txt
   git commit --amend --no-edit
   git show --stat HEAD            # both files in one commit
   ```


[↑ Back to TOC](#table-of-contents)

## Part 2 — Rebase across divergence (with a conflict)

1. Build the classic fork: feature branches off, `main` moves on, **both touch the same line**:

   ```bash
   git switch -c feature/parser
   echo "parser: v1" >> app.txt && git add . && git commit -m "Add parser"
   echo "parser: tuned" >> app.txt && git add . && git commit -m "Tune parser"
   git switch main
   sed -i 's/v1/v2 (perf rewrite)/' app.txt && git add . && git commit -m "Perf rewrite of core"
   git lg                          # two diverged lines
   ```

2. Rebase the feature onto the new main:

   ```bash
   git switch feature/parser
   git rebase main
   ```

   It conflicts on `app.txt` (both changed the `v1` region). Read the message — Git names the commit being replayed.

3. First practice the exit: `git rebase --abort`, confirm `git lg` shows the pre-rebase fork. Then rebase again and resolve for real:

   ```bash
   git rebase main
   # edit app.txt: keep main's "v2 (perf rewrite)" line AND the parser lines, remove markers
   git add app.txt
   git rebase --continue           # second commit applies cleanly
   git lg                          # linear: main's commit, then parser commits — NEW hashes
   ```

4. Merge into main and observe the fast-forward payoff:

   ```bash
   git switch main && git merge feature/parser    # "Fast-forward"
   git branch -d feature/parser
   ```


[↑ Back to TOC](#table-of-contents)

## Part 3 — Interactive rebase: from shame to PR-ready

1. Manufacture an honest mess:

   ```bash
   git switch -c feature/export
   echo "export: csv" > export.txt   && git add . && git commit -m "Add export"
   echo "fix: header row" >> export.txt && git add . && git commit -m "fix"
   echo "export: json" > export-json.txt  && git add . && git commit -m "also json maybe?"
   echo "fix: comma bug" >> export.txt && git add . && git commit -m "aaargh"
   echo "# CSV export"  > export-csv.md
   echo "# JSON export" > export-json.md
   git add . && git commit -m "docs"
   git lg | head -6                # five commits, two of them embarrassing
   ```

   The JSON work lives in its own file on purpose: moving `aaargh` (a CSV fix) above the JSON commit in the next step then can't conflict. Reordering commits that touch the *same* lines does conflict — you'd resolve it exactly like Part 2.

2. Edit the sequence:

   ```bash
   git rebase -i main
   ```

   Arrange the todo list (remember: oldest first; reorder/edit lines; recent Git shows each line as `pick <hash> # <subject>`):

   ```
   pick   <hash> Add export
   fixup  <hash> fix
   fixup  <hash> aaargh
   reword <hash> also json maybe?
   pick   <hash> docs
   ```

   At the reword stop, change the message to `Add JSON export format`. Result:

   ```bash
   git lg | head -4       # three commits: "Add export", "Add JSON export format", "docs"
   ```

3. Split the docs commit — it mixes two concerns (CSV docs and JSON docs):

   ```bash
   git rebase -i main      # change the docs line from pick to: edit
   # when the rebase stops there:
   git reset HEAD~         # undo the commit, keep its changes in the working tree
   git status --short      # both .md files are untracked again (the commit created them)
   git add export-csv.md && git commit -m "Document CSV export"
   git add export-json.md && git commit -m "Document JSON export"
   git rebase --continue
   git lg | head -5        # four commits now
   ```

   When the two concerns sit in **one tracked file**, stage part of it with `git add -p <file>` instead. For a file that the split commit *created*, `git reset HEAD~` leaves it untracked and `git add -p` reports "No changes" — run `git add -N <file>` (intent to add) first so `-p` can see it.


[↑ Back to TOC](#table-of-contents)

## Part 4 — `--fixup` and `--autosquash`: the professional loop

```bash
git switch -c feature/auth main
echo "auth: basic" > auth.txt && git add . && git commit -m "Add basic auth"
echo "auth: tokens" > token.txt && git add . && git commit -m "Add token auth"
# you spot a bug in the FIRST commit while working:
sed -i 's/basic/basic (fixed quoting)/' auth.txt
git add . && git commit --fixup :/"Add basic auth"
git lg | head -4                  # note the "fixup! Add basic auth" commit
git rebase -i --autosquash main   # todo arrives PRE-ARRANGED — just save and quit
git lg | head -3                  # two clean commits; the fixup melted into its target
```

> The token code goes into its own file so the fixup can slide under "Add token auth" cleanly. If the fixup edited a line *next to* lines a later commit added, moving it earlier would conflict — autosquash moves commits; it doesn't make overlapping edits disappear.


[↑ Back to TOC](#table-of-contents)

## Part 5 — Botch a rewrite, recover

1. Destroy good work with a careless interactive rebase:

   ```bash
   git switch main && git merge feature/export    # fast-forward: main now ends with the export commits
   git rebase -i HEAD~3            # now DELETE one of the pick lines entirely; save
   git lg | head -5                # a commit is gone
   ```

2. Recover via reflog:

   ```bash
   git reflog | head -8            # find "rebase (start)" at HEAD@{n}; the line just BELOW it, HEAD@{n+1}, is your old tip
   git reset --hard HEAD@{<n+1>}   # or: git reset --hard ORIG_HEAD  (set by the rebase)
   git lg | head -5                # restored
   ```


[↑ Back to TOC](#table-of-contents)

## Part 6 — Force-push etiquette (both platforms)

1. Create `rewrite-lab` (empty) on both forges; push the *messy-then-cleaned* world:

   ```bash
   git remote add github  git@github.com:<your-username>/rewrite-lab.git
   git remote add forgejo forgejo-local:coursemaster/rewrite-lab.git
   git push -u github main && git push forgejo main
   git switch -c feature/cleanup
   echo "wip" >> app.txt && git add . && git commit -m "wip"
   echo "more" >> app.txt && git add . && git commit -m "more wip"
   git push -u github feature/cleanup && git push forgejo feature/cleanup
   ```

2. Clean the **pushed** feature branch (allowed: it's yours alone), then publish the rewrite:

   ```bash
   git rebase -i main              # squash "more wip" into "wip", reword to "Add app notes"
   git push github feature/cleanup            # REJECTED — non-fast-forward
   git push --force-with-lease github feature/cleanup    # accepted
   git push --force-with-lease forgejo feature/cleanup
   ```

3. Now test the Golden Rule's *enforcement* on a shared branch. On Forgejo (as `coursemaster`): repo **Settings → Branches → protect `main`** with force-push disabled (Lab 07 style). Then try to rewrite published main:

   ```bash
   git switch main
   git commit --amend -m "Rewriting shared history, what could go wrong"
   git push --force-with-lease forgejo main
   ```

   ✅ **The server refuses.** Protected branches are the Golden Rule, mechanized. Repair your local main:

   ```bash
   git reset --hard forgejo/main
   ```

4. **Track A:** GitHub enforces the same via Settings → Branches/Rulesets (enable "Block force pushes" on a repo of yours and repeat — same refusal, different forge).


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. After Part 1's amend, the commit hash changed. What happened to the original commit?
2. During Part 2's rebase conflict, what two "sides" were in conflict — and why did the conflict happen *now* instead of at merge time?
3. `squash` vs `fixup` in a todo list — the difference?
4. Why was rewriting `feature/cleanup` after pushing acceptable, but rewriting `main` not — even though both were published?
5. What exactly does `--force-with-lease` check that `--force` doesn't, and what failure does it prevent?

<details>
<summary>Answers</summary>

1. Nothing — it still exists, unreferenced by any branch, reachable through the reflog until GC; the branch simply points at a replacement.
2. The replayed feature commit ("theirs" during rebase) against the new base including main's perf rewrite ("ours"). Rebase surfaces conflicts commit-by-commit at integration-with-base time, instead of accumulating them into one merge-time pile.
3. Both meld a commit into its predecessor; `squash` combines both messages for editing, `fixup` discards the melded commit's message.
4. The Golden Rule is about *who builds on the commits*: a personal PR branch has no downstream consumers; `main` is the branch everyone bases work on. Publishing isn't the criterion — basing is.
5. It verifies the remote ref still points where your last fetch recorded; it fails if anyone pushed meanwhile — preventing you from silently erasing a teammate's commits, which plain `--force` would do.

</details>

[← Theory](09-rewriting-history.md) · [Next module: Advanced Merging →](10-advanced-merging.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
