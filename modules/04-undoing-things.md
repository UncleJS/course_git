# Module 04 — Undoing Things

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](03-inspecting-history.md) · [Course home](../README.md) · [Lab](04-undoing-things-lab.md) · [Next →](05-branching-merging.md)

> **Level:** Beginner · **Theory time:** ~60 min · **Lab time:** ~60 min

The promise of version control is *fearlessness* — and this module is where the promise is kept. Git offers a family of undo tools, each scoped to a different kind of mistake: an unwanted edit, a wrong staging decision, a bad commit, a published bad commit, work interrupted mid-flight, or the apparently-catastrophic "I just lost everything". By the end you'll know which tool fits which mistake, which ones are genuinely destructive, and why almost nothing committed is ever truly lost.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. A map of mistakes](#1-a-map-of-mistakes)
- [2. `git restore` — surgical, file-scoped undo](#2-git-restore--surgical-file-scoped-undo)
- [3. `git reset` — moving the branch itself](#3-git-reset--moving-the-branch-itself)
  - [Fixing the last commit — `git commit --amend`](#fixing-the-last-commit--git-commit---amend)
  - [The golden rule of reset](#the-golden-rule-of-reset)
- [4. `git revert` — undo as a new commit](#4-git-revert--undo-as-a-new-commit)
- [5. `git stash` — the pause button](#5-git-stash--the-pause-button)
- [6. `git reflog` — the safety net](#6-git-reflog--the-safety-net)
- [7. `git clean` — removing untracked files](#7-git-clean--removing-untracked-files)
- [8. Choosing the right undo — the flowchart](#8-choosing-the-right-undo--the-flowchart)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Discard working-tree and staged changes precisely with `git restore`.
2. Explain and use the three modes of `git reset` against the three-trees model.
3. Choose correctly between `reset` (private history) and `revert` (shared history).
4. Shelve and resume work-in-progress with the stash.
5. Recover "lost" commits with the reflog.
6. Know the short list of operations that can permanently destroy work.


[↑ Back to TOC](#table-of-contents)

---

## 1. A map of mistakes

Every undo scenario is "some tree has content I don't want". Match the mistake to the tool:

| The mistake | The tool | Destroys anything? |
|-------------|----------|--------------------|
| Bad *unstaged* edit in a file | `git restore <file>` | ⚠️ yes — the edit (it was never recorded) |
| Staged something prematurely | `git restore --staged <file>` | no — edit stays in working tree |
| Need an old version of one file | `git restore --source <rev> <file>` | overwrites working copy |
| Last commit has wrong message/content | `git commit --amend` (§3 below; more in Module 09) | replaces it — fine while unpushed |
| Last N commits shouldn't exist (unpushed) | `git reset` | depends on mode — see below |
| A *pushed* commit was wrong | `git revert` | no — adds an inverse commit |
| Interrupted mid-task | `git stash` | no — shelves it |
| "I lost a commit / branch!" | `git reflog` | no — it finds things |
| Untracked junk everywhere | `git clean` | ⚠️ yes — untracked files |


[↑ Back to TOC](#table-of-contents)

## 2. `git restore` — surgical, file-scoped undo

`restore` is the modern, single-purpose tool (it took over these jobs from the overloaded `git checkout` in Git 2.23 — you'll still see `checkout -- <file>` in older docs; same behavior).

```bash
git restore src/app.js              # working tree ← index   (discard unstaged edits)
git restore --staged src/app.js     # index ← HEAD           (unstage; edits survive)
git restore --staged --worktree src/app.js   # both at once  (back to HEAD entirely)
git restore --source HEAD~3 src/app.js       # working tree ← an old commit
```

In three-trees terms: `restore` copies content *backwards* — from index to working tree, or from HEAD (or any `--source`) to index and/or working tree.

⚠️ Plain `git restore <file>` is one of the few genuinely destructive commands: the unstaged edits it discards were never recorded anywhere, so nothing can bring them back. Run `git diff` first; make "look, then leap" a reflex.


[↑ Back to TOC](#table-of-contents)

## 3. `git reset` — moving the branch itself

Where `restore` works on files, `reset` works on *the branch pointer*. `git reset <rev>` says: "make the current branch point at `<rev>`" — and its **mode** decides what happens to the index and working tree:

| Mode | Branch/HEAD | Index | Working tree | Net effect |
|------|:----------:|:-----:|:------------:|------------|
| `--soft` | moves | untouched | untouched | commits dissolve into *staged* changes |
| `--mixed` (default) | moves | reset to HEAD | untouched | commits dissolve into *unstaged* changes |
| `--hard` | moves | reset | **reset** ⚠️ | commits and local changes vanish from view |

```mermaid
flowchart TB
    subgraph "git reset <rev> — what gets reset"
        A["--soft<br/>HEAD only"] --> B["--mixed<br/>HEAD + index"] --> C["--hard<br/>HEAD + index + working tree"]
    end
```

Worked example — undo the last two commits but keep all the work, recombining it into one commit:

```bash
git reset --soft HEAD~2     # branch now 2 back; both commits' changes sit staged
git commit -m "Combined: implement and document the feature"
```

The same with `--mixed` leaves the changes unstaged (re-compose with `add -p`); with `--hard` the changes are gone from all three trees.

Two critical clarifications about `--hard`:

- It is **safe for committed work** in the sense that the commits still exist in the object database — the reflog (§6) can bring them back.
- It is **fatal for uncommitted work**: working-tree changes it wipes were never stored. This is the most common way people genuinely lose work with Git. Treat `reset --hard` like a chainsaw: superb tool, two hands, eye protection.

> 💡 `git reset <rev> -- <path>` (a path-limited reset) doesn't move the branch at all — it copies that path from `<rev>` into the index only. It's the old-style spelling of `git restore --staged --source <rev> <path>`.

### Fixing the last commit — `git commit --amend`

The most common "bad commit" is the one you made thirty seconds ago: a typo in the message, or a file you forgot to stage. `--amend` replaces the last commit with a corrected one:

```bash
git commit --amend -m "Fix login redirect"     # new message, same content
git add forgotten.txt
git commit --amend --no-edit                    # add the staged file, keep the message
```

Amending does not edit the old commit — commits are immutable. It builds a **new** commit (new hash) from the current index and moves the branch to it; the old one stays reachable through the reflog (§6). That makes it a small history rewrite, so the same rule as `reset` applies: **amend only commits you have not pushed.** Module 09 covers rewriting older commits.

### The golden rule of reset

**Never `reset` commits you have pushed and others may have based work on.** Resetting moves your branch backwards; the next push gets rejected, and force-pushing rewrites history under your collaborators' feet (the full etiquette is Module 09). For anything already shared, use the tool built for that:


[↑ Back to TOC](#table-of-contents)

## 4. `git revert` — undo as a new commit

`revert` doesn't delete anything. It computes the *inverse patch* of a commit and records it as a **new commit on top**:

```mermaid
gitGraph
    commit id: "A"
    commit id: "B (bad)"
    commit id: "C"
    commit id: "revert-of-B"
```

```bash
git revert <bad-commit>          # one inverse commit, editor opens for message
git revert --no-edit <bad>       # accept the default message
git revert --no-commit A B C     # stage several inversions, commit once
git revert -m 1 <merge-commit>   # revert a merge, keeping parent #1's line (Module 10)
```

History only moves forward, so nothing anyone fetched becomes invalid — which is why **revert is the only acceptable undo for shared branches**. The trade-off: the bad commit remains visible in history. That's a feature in professional settings — the record shows the mistake *and* its correction, and `git log` explains both.

Decision rule, worth memorizing:

> **Not yet pushed → reset (or amend). Pushed → revert.**


[↑ Back to TOC](#table-of-contents)

## 5. `git stash` — the pause button

You're mid-change, tests failing, and an urgent fix is needed *now* on a clean tree. Stash shelves your uncommitted state (staged + unstaged) and restores a clean working tree:

```bash
git stash push -m "WIP: half-done validation rework"
# ... do the urgent thing, commit it ...
git stash pop                    # re-apply newest stash and drop it
```

The toolbox:

| Command | Effect |
|---------|--------|
| `git stash` / `stash push -m "<msg>"` | shelve tracked changes (always use `-m`; "WIP on main" ages badly) |
| `git stash -u` | include untracked files too |
| `git stash list` | the stack: `stash@{0}` newest |
| `git stash show -p stash@{1}` | inspect before applying |
| `git stash apply stash@{1}` | re-apply but keep it on the stack |
| `git stash pop` | apply + drop (only drops if it applied cleanly) |
| `git stash branch <name>` | new branch from where you stashed, apply there — the escape hatch when the stash no longer applies cleanly |
| `git stash drop stash@{0}` / `clear` | ⚠️ discard one / all (see below for recovery) |

Stashes are real commit objects under the hood, but they're *not on any branch* and not pushed — a stash is a sticky note, not storage. Anything alive for more than a day deserves a real branch (Module 05 makes those cheap).

Because a stash is a commit, a dropped stash is usually recoverable until garbage collection prunes it. `git stash drop` prints the hash it dropped — `Dropped stash@{0} (3c1f…)` — so `git stash apply 3c1f…` brings it back. If that output scrolled away, `git fsck --unreachable | grep commit` lists candidate commits; inspect them with `git show <hash>`.


[↑ Back to TOC](#table-of-contents)

## 6. `git reflog` — the safety net

Here is the fact that converts Git anxiety into Git confidence: **Git almost never deletes commits; it only moves labels.** When you `reset --hard`, the commits don't evaporate — your branch just stops pointing at them. And Git keeps a private journal of *every* position HEAD and each branch has occupied:

```bash
git reflog
```

```
3f8a2e1 HEAD@{0}: reset: moving to HEAD~2
9c4d7b0 HEAD@{1}: commit: Add rate limiting     ← there's your "lost" commit
1e5f3a9 HEAD@{2}: commit: Fix login redirect
```

Recovery is then ordinary Git:

```bash
git reset --hard 9c4d7b0          # move the branch right back
# or, less invasively:
git branch rescued 9c4d7b0        # park a branch on it, inspect at leisure
```

The reflog records commits, resets, checkouts, merges, rebases — every HEAD movement — for (by default) at least 30–90 days. Limits worth knowing: it is **strictly local** (never pushed; a fresh clone has none of your reflog) and it can't recover what was never committed.

For truly exotic situations, `git fsck --lost-found` (which implies `--no-reflogs`) scans the object database for commits that nothing — not even the reflog — points at (Module 11).


[↑ Back to TOC](#table-of-contents)

## 7. `git clean` — removing untracked files

The inverse problem: the working tree is littered with *untracked* files (generated artifacts, extracted archives, experiment scraps) and you want them gone.

```bash
git clean -nd      # DRY RUN: list what would be deleted (n = dry, d = incl. dirs)
git clean -fd      # ⚠️ actually delete untracked files and directories
git clean -fdx     # ⚠️⚠️ ALSO delete ignored files (build caches, .env!)
```

`clean` deletes untracked files — exactly the files Git has no copy of. It refuses to run without `-f` (or `-n`) for that reason. The discipline: **never `-f` without `-n` first**, and think twice about `-x` (it will take your `.env`).


[↑ Back to TOC](#table-of-contents)

## 8. Choosing the right undo — the flowchart

```mermaid
flowchart TD
    Q1{"Is the unwanted change<br/>committed?"} -->|no| Q2{"Staged?"}
    Q2 -->|no| R1["git restore <file><br/>(or git stash if you might want it back)"]
    Q2 -->|yes| R2["git restore --staged <file><br/>then restore if also unwanted"]
    Q1 -->|yes| Q3{"Pushed / shared?"}
    Q3 -->|no| R3["git reset --soft/--mixed to recompose<br/>--hard only to discard outright"]
    Q3 -->|yes| R4["git revert <commit>"]
    Q1 -->|"it's GONE!"| R5["git reflog → find hash →<br/>branch or reset back to it"]
```

And the complete list of ways to *permanently* lose work with Git — notice how short it is:

1. `git restore` / `reset --hard` / `checkout` over **uncommitted** changes.
2. `git clean -f` on untracked files (worse with `-x`).
3. `git stash drop`/`clear` on a stash you needed — recoverable at first (§5), but lost for good once garbage collection prunes the unreachable commit.
4. Deleting the repository directory itself with no remote pushed.

Everything committed and everything pushed is, for practical purposes, indestructible. Commit early, commit often, push regularly — and Git becomes the safest place your work has ever lived.


[↑ Back to TOC](#table-of-contents)

## Summary

- `restore` = file-scoped: discard edits (`<file>`), unstage (`--staged`), resurrect old versions (`--source <rev>`).
- `commit --amend` replaces the last commit (new hash) — unpushed commits only.
- `reset` = branch-scoped: `--soft` (keep staged) / `--mixed` (keep unstaged) / `--hard` (⚠️ discard). Reflog can undo the branch move; nothing can undo wiped *uncommitted* edits.
- **Unpushed → reset; pushed → revert.** Revert adds an inverse commit and never rewrites shared history.
- Stash shelves WIP (always `-m`); `stash branch` rescues stale stashes; stashes are sticky notes, not storage.
- Reflog is the local journal of every HEAD move — the answer to nearly every "I lost it" panic.
- `clean -nd` before `clean -fd`, always; `-x` also takes ignored files like `.env`.

**Next:** break things on purpose and rescue them in the [Module 04 lab](04-undoing-things-lab.md). Then the course's center of gravity: branching and merging.

[← Previous](03-inspecting-history.md) · [Next module: Branching & Merging →](05-branching-merging.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
