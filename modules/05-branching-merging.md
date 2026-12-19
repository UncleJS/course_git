# Module 05 — Branching & Merging

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](04-undoing-things.md) · [Course home](../README.md) · [Lab](05-branching-merging-lab.md) · [Next →](06-remotes-synchronization.md)

> **Level:** Beginner→Intermediate · **Theory time:** ~70 min · **Lab time:** ~75 min

Branching is Git's killer feature, and this module is the hinge of the whole course. Everything before it was about one line of history; everything after it — remotes, pull requests, rebasing, cherry-picking — is about *many* lines of history and how they meet. The two central ideas: **a branch is just a movable pointer to a commit** (41 bytes, free, instant), and **a merge is Git combining two snapshots relative to their common ancestor** — automatically when possible, with your help when not.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. What a branch actually is](#1-what-a-branch-actually-is)
- [2. The branching toolkit](#2-the-branching-toolkit)
  - [Detached HEAD — not an error, a mode](#detached-head--not-an-error-a-mode)
- [3. Merging](#3-merging)
  - [Case 1 — fast-forward: nothing to merge, just catch up](#case-1--fast-forward-nothing-to-merge-just-catch-up)
  - [Case 2 — three-way merge: histories truly diverged](#case-2--three-way-merge-histories-truly-diverged)
- [4. Conflicts — Git asking a fair question](#4-conflicts--git-asking-a-fair-question)
- [5. Branch hygiene](#5-branch-hygiene)
  - [`git merge --squash` — a preview](#git-merge---squash--a-preview)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Explain what a branch physically is, and why creating one is instant.
2. Create, switch, rename, list, and delete branches; work safely in detached HEAD.
3. Predict whether a merge will be a fast-forward or a three-way merge, and force a merge commit when the record matters.
4. Read conflict markers, resolve conflicts calmly, and abort cleanly when needed.
5. Keep a repository's branch list tidy.


[↑ Back to TOC](#table-of-contents)

---

## 1. What a branch actually is

Strip away the mystique: **a branch is a file containing a 40-character commit hash.** Look for yourself in any repo:

```bash
cat .git/refs/heads/main
# 1f7c3a9e2b8d4f6a0c5e7d9b1a3f5c7e9d2b4a6f
```

> 💡 Don't be surprised if that file is missing. Git may store refs elsewhere: `git gc` and `git clone` pack them into the single file `.git/packed-refs`, and newer repositories can use the *reftable* backend, where there are no per-branch files at all. The robust way to read a branch is to ask Git: `git rev-parse main`. The model — a name pointing at one commit — is the same either way.

That's the entire data structure. "Branch `main`" means "the line of history ending at the commit this file names". Three consequences fall out immediately:

- **Creating a branch is instant and free** — write 41 bytes. No copying of files, ever. (Subversion users: unlearn everything.)
- **Committing moves the current branch forward automatically.** A commit is created with the old tip as parent, then the pointer file is updated. That's all "being on a branch" means.
- **`HEAD` is a pointer to a pointer**: the file `.git/HEAD` usually contains `ref: refs/heads/main` — *which branch you're on*. Switching branches = changing one line in that file (plus updating your working tree to match).

```mermaid
gitGraph
    commit id: "C1"
    commit id: "C2"
    branch feature
    checkout feature
    commit id: "C3"
    checkout main
    commit id: "C4"
```

Above: `main` points at C4, `feature` points at C3, and both lines share C1–C2. Nothing was copied — the two branches are two pointer files into one shared graph.


[↑ Back to TOC](#table-of-contents)

## 2. The branching toolkit

```bash
git branch                      # list local branches; * marks the current one
git branch -vv                  # + tip hash, subject, upstream (Module 06)
git branch feature/login        # create — pointing at HEAD — but stay put
git switch feature/login        # move HEAD (and working tree) there
git switch -c feature/signup    # create AND switch, the everyday form
git switch -                    # back to the previous branch (like cd -)
git branch -m old new           # rename
git branch -d feature/login     # delete a MERGED branch
git branch -D feature/login     # ⚠️ delete even if unmerged (commits → reflog)
```

> 💡 `git switch` (2.23+) took the branch-switching half of old `git checkout`; `git restore` (Module 04) took the file half. Tutorials using `checkout` for either still work — but the new commands can't be confused with each other, which is the point.

Naming conventions: short-lived branches get descriptive, slash-namespaced names — `feature/login-form`, `fix/issue-142`, `docs/api-examples`. Slashes group naturally in tooling and forge UIs.

Switching with uncommitted changes? Git protects you: if your changes would be overwritten by the switch it refuses, and you choose — commit them, stash them (Module 04), or discard them. Changes that *don't* conflict simply ride along to the new branch.

### Detached HEAD — not an error, a mode

```bash
git switch --detach v1.0        # or: git checkout a1b2c3d
```

`HEAD` now points *directly at a commit* instead of at a branch. This is the right mode for **inspection**: look around, build, run tests at any historical point. The caveat: if you *commit* here, no branch moves with you, so your new commits are reachable only via the reflog. The exit is always the same — if you made nothing, `git switch main`; if you made something worth keeping, `git switch -c rescue-branch` first. Git even prints exactly this advice when you detach.


[↑ Back to TOC](#table-of-contents)

## 3. Merging

`git merge <other>` means: **bring `<other>`'s history into the current branch.** You always merge *into* where you stand. Two distinct things can happen.

### Case 1 — fast-forward: nothing to merge, just catch up

If the current branch's tip is an *ancestor* of the other branch's tip — you have no commits the other lacks — there is nothing to combine. Git simply slides the pointer forward:

```mermaid
gitGraph
    commit id: "C1"
    commit id: "C2"
    branch feature
    commit id: "C3"
    commit id: "C4"
```

`main` at C2, `feature` at C4, and C2 is C4's ancestor → `git merge feature` (from `main`) just moves `main` to C4. No new commit, no possible conflict. History stays a straight line — as if the branch had never existed.

That last property cuts both ways. Sometimes you *want* the record to show "a feature landed here, as a unit":

```bash
git merge --no-ff feature      # force a real merge commit even when ff is possible
```

Forges use exactly this when you click "Create a merge commit" on a pull request (Module 07). Conversely `git merge --ff-only` refuses to do anything *but* fast-forward — useful in scripts that must never create surprise merge commits.

### Case 2 — three-way merge: histories truly diverged

If both branches have commits the other lacks, Git finds three points: the two tips (**ours** and **theirs**) and their **merge base** (nearest common ancestor — `git merge-base A B` shows it). Comparing each tip against the base tells Git what each side changed; combining both sets of changes produces the merged snapshot, recorded as a **merge commit with two parents**:

```mermaid
gitGraph
    commit id: "C1"
    commit id: "C2 (base)"
    branch feature
    commit id: "C3"
    checkout main
    commit id: "C4"
    merge feature id: "M"
```

`M^1` is C4 (the branch you were on), `M^2` is C3 (the branch you merged) — Module 03's `^N` syntax finally pays off. Changes to *different files*, or different regions of the same file, merge automatically and silently. The interesting case is when they don't:


[↑ Back to TOC](#table-of-contents)

## 4. Conflicts — Git asking a fair question

A **conflict** is not an error and not a failure. It means both branches changed the *same lines* (or one edited a file the other deleted), and no algorithm can know which change should win — so Git stops and asks the one entity with authority: you.

When it happens, `git merge` reports the conflicted files and pauses mid-merge. `git status` shows them under "Unmerged paths". Inside each conflicted file:

```
<<<<<<< HEAD
the wording your current branch chose
=======
the wording the other branch chose
>>>>>>> feature/rewrite
```

Everything between `<<<<<<<` and `=======` is **ours** (current branch); between `=======` and `>>>>>>>` is **theirs** (the branch being merged). Resolution is honest manual work:

1. Open the file; for each conflict block decide — keep ours, keep theirs, combine, or write something new entirely.
2. **Delete the marker lines.** The markers are not syntax Git removes later; the file's final content is literally what you leave behind.
3. `git add <file>` — staging is how you declare "this file is resolved".
4. When `git status` shows no unmerged paths: `git commit`. Git proposes a standard merge message; the merge commit gets its two parents automatically.

Escape hatches and helpers:

```bash
git merge --abort            # stop entirely; back to the pre-merge state
git restore --ours  <path>   # take our side of a file wholesale (then git add)
git restore --theirs <path>  # take their side wholesale (then git add)
                             # (older spelling: git checkout --ours/--theirs <path>)
git diff                     # during a conflict: shows remaining conflict regions
git log --merge -p           # just the commits, from both sides, that touch the conflicted area
git mergetool                # open a configured 3-way visual tool
```

> 💡 Make conflicts easier to read with `git config --global merge.conflictStyle zdiff3`. Markers then also show the **base** version (between `|||||||` and `=======`) — what the line looked like before either side changed it — which often makes each side's intent obvious.

Calm beats clever: read both sides, think about *intent* (what was each author trying to do?), test before committing if the change is behavioral. And if the merge was a mistake to begin with, `--abort` costs nothing.

> 💡 Conflict *prevention* is mostly social: small branches, merged often, touching focused areas. A branch that lives for six weeks across a refactor will conflict; no tool fixes that. Module 10 covers the advanced machinery (`rerere`, merge strategies) for when conflicts are unavoidable.


[↑ Back to TOC](#table-of-contents)

## 5. Branch hygiene

Merged branches are safe to delete — their commits are in the graph forever; only the 41-byte pointer goes away. Audit and tidy regularly:

```bash
git branch --merged          # branches fully contained in HEAD → safe to delete
git branch --no-merged       # branches with unique work — investigate before -D
git branch --merged | grep -vE '^[*+]|^\s*main$' | xargs -r git branch -d   # (review first!)
```

A repository where `git branch` fits on one screen is a repository whose state someone actually understands. Delete on merge; the forges even offer a checkbox for it (Module 07).

### `git merge --squash` — a preview

```bash
git merge --squash feature   # stage feature's combined diff; no commit, no merge parents
git commit -m "Add feature X"
```

This takes the branch's *changes* without its *history* — one clean commit, no second parent. It's one of the three PR-merge options every forge offers; the trade-offs get full treatment in Modules 07 and 09.


[↑ Back to TOC](#table-of-contents)

## Summary

- A branch is a 41-byte pointer file; HEAD points at the current branch; committing moves the branch. Creation and switching are instant.
- `switch -c` to start work, `switch -` to bounce back, `-d` to delete merged branches; detached HEAD is inspection mode — branch before committing there.
- Merge = bring another history into the current branch. Ancestor tip → **fast-forward** (pointer slide, no commit; `--no-ff` to force a record). Diverged → **three-way merge** from the merge base, producing a two-parent merge commit.
- Conflicts are questions, not failures: edit between the markers, remove the markers, `add` to mark resolved, `commit`; `--abort` to walk away.
- Tidy branches after merging; `--merged`/`--no-merged` tell you which is which.

**Next:** the [Module 05 lab](05-branching-merging-lab.md) — build a multi-branch history, watch both merge types happen, and resolve real conflicts. Then Module 06 takes branches across the network.

[← Previous](04-undoing-things.md) · [Next module: Remotes & Synchronization →](06-remotes-synchronization.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
