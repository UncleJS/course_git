# Module 09 — Rewriting History

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](08-tags-releases.md) · [Course home](../README.md) · [Lab](09-rewriting-history-lab.md) · [Next →](10-advanced-merging.md)

> **Level:** Intermediate · **Theory time:** ~75 min · **Lab time:** ~75 min

Here begins advanced Git. Everything so far *added* history; this module **rewrites** it — amending commits, replaying branches with `rebase`, and reshaping whole sequences with interactive rebase. These tools produce the clean, reviewable histories that professional teams prize. They are also the tools with which people genuinely frighten themselves, so the module is equally about the safety doctrine: *what rewriting really does* (hint: nothing is edited, ever), **the Golden Rule** of what you must never rewrite, and the polite way to publish rewritten work (`--force-with-lease`).

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. The physics: commits are immutable](#1-the-physics-commits-are-immutable)
- [2. `git commit --amend` — fix the last commit](#2-git-commit---amend--fix-the-last-commit)
- [3. `git rebase` — replay onto a new base](#3-git-rebase--replay-onto-a-new-base)
  - [Conflicts mid-rebase](#conflicts-mid-rebase)
  - [Rebase vs merge — the eternal question, answered boringly](#rebase-vs-merge--the-eternal-question-answered-boringly)
- [4. Interactive rebase — the history editor](#4-interactive-rebase--the-history-editor)
  - [Splitting a commit (the `edit` superpower)](#splitting-a-commit-the-edit-superpower)
  - [`--autosquash` — cleanup that plans itself](#--autosquash--cleanup-that-plans-itself)
- [5. Recovering from a botched rewrite](#5-recovering-from-a-botched-rewrite)
- [6. Publishing rewritten history — force-push etiquette](#6-publishing-rewritten-history--force-push-etiquette)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Explain why "rewriting" always means *replacing* commits, and what that implies for collaborators.
2. Amend the last commit; recognize when amending is forbidden.
3. Rebase a branch onto a new base, resolving conflicts mid-flight; abort cleanly.
4. Use interactive rebase to reorder, reword, squash, split, and drop commits; automate fixups with `--autosquash`.
5. State the Golden Rule and apply force-push etiquette (`--force-with-lease`).
6. Recover from any botched rewrite via the reflog.


[↑ Back to TOC](#table-of-contents)

---

## 1. The physics: commits are immutable

Module 02 planted the fact; now it bears weight. A commit's ID is a hash of its content, metadata, *and parent*. Therefore **no commit can be changed** — `--amend` and `rebase` create **new** commits that resemble the old ones, then move branch pointers to the replacements. The originals remain in the object database until garbage collection, and the reflog keeps them findable: by default reflog entries expire after 90 days (`gc.reflogExpire`), and entries for commits no longer reachable from any branch after 30 days (`gc.reflogExpireUnreachable`).

```mermaid
flowchart LR
    subgraph "after amending C"
        A2["A"] --> B2["B"] --> C2["C' (new hash)"]
        B2 -.-> C1["C (orphaned,<br/>reflog keeps it)"]
    end
```

Two consequences run the whole module:

- **Safety:** a botched rewrite is nearly always recoverable — the old commits still exist; reflog finds them (Module 04).
- **Danger:** anyone who *based work on* the old commits now builds on orphans. Their next push or pull becomes a mess of duplicate commits and conflicts. Hence:

> ### The Golden Rule
> **Never rewrite commits that others may have based work on.** In practice: rewrite freely anything unpushed, and anything pushed *only* to a personal branch nobody else touches. Never rewrite `main` or any shared branch.

Everything else in this module is technique; that paragraph is the law.


[↑ Back to TOC](#table-of-contents)

## 2. `git commit --amend` — fix the last commit

The smallest rewrite: replace the tip commit.

```bash
git commit --amend                     # re-open the message editor
git commit --amend -m "Better message" # replace message directly
git add forgotten.txt
git commit --amend --no-edit           # add staged changes; keep the message
```

Amend folds whatever is *staged* into a brand-new commit that replaces HEAD. Typo in the message, file you forgot, debug line you left in — amend is the answer, **provided the commit is unpushed** (else Golden Rule + §6).


[↑ Back to TOC](#table-of-contents)

## 3. `git rebase` — replay onto a new base

The scenario: you branched from `main` at commit B; meanwhile `main` advanced to D. A merge would entangle the histories. **Rebase replays your commits on top of the new `main`** as if you had started there:

```mermaid
gitGraph
    commit id: "A"
    commit id: "B"
    branch feature
    commit id: "X"
    commit id: "Y"
    checkout main
    commit id: "C"
    commit id: "D"
```

```bash
git switch feature
git rebase main          # X,Y are replayed as X',Y' on top of D
```

```mermaid
gitGraph
    commit id: "A"
    commit id: "B"
    commit id: "C"
    commit id: "D"
    branch feature
    commit id: "X'"
    commit id: "Y'"
```

X′ and Y′ contain the same *changes* as X and Y but have new parents — therefore new hashes: replacement, not relocation. The payoffs: the feature now applies to current code, conflicts surface *now* (one commit at a time, while context is fresh) rather than in one giant merge later, and the eventual merge into `main` is a clean fast-forward.

### Conflicts mid-rebase

Rebase applies your commits one by one; any of them can conflict with the new base. Git pauses *on that commit*:

```bash
# fix the conflicted files (same markers, same craft as Module 05) …
git add <resolved-files>
git rebase --continue          # proceed to the next commit
git rebase --skip              # or: drop this commit entirely
git rebase --abort             # or: forget the whole rebase, restore the branch exactly
```

`--abort` is total: the branch returns to its pre-rebase state. There is no half-rebased limbo to fear.

### Rebase vs merge — the eternal question, answered boringly

Both integrate work; they record different *stories*. Merge preserves what actually happened (parallel work, joined) at the cost of a knotty graph; rebase presents an idealized linear sequence at the cost of rewriting (and the Golden Rule). The professional synthesis most teams converge on:

> **Rebase your own unpushed/private work to keep it current and clean; merge (via PR) to integrate it into shared branches.** `pull --rebase` (Module 06) is this doctrine applied to everyday sync.

`git rebase --onto <newbase> <oldbase> <branch>` is the precision variant — "take the commits after `<oldbase>` and transplant them onto `<newbase>`" — for surgical cases like moving a branch off an abandoned parent branch. And `--update-refs` drags stacked branch pointers along during a rebase — a lifesaver for stacked-PR workflows.


[↑ Back to TOC](#table-of-contents)

## 4. Interactive rebase — the history editor

`git rebase -i <base>` opens *the todo list*: your commits since `<base>`, oldest first, each with a command you may edit:

```
pick a1b2c3d Add login endpoint
pick f6e5d4c fix typo
pick 9c8b7a6 Add login tests
pick 3e2d1c0 oops forgot assert
```

| Command | Effect |
|---------|--------|
| `pick` | keep as is |
| `reword` | keep, but stop to edit the message |
| `edit` | stop *after applying* — amend content, even split the commit |
| `squash` | meld into the previous commit; combine both messages |
| `fixup` | meld into the previous commit; discard this message |
| `drop` (or delete line) | remove the commit |
| *reorder lines* | reorder the commits |

The canonical cleanup of the list above — typo-fix into its parent, forgotten-assert into the tests:

```
pick   a1b2c3d Add login endpoint
fixup  f6e5d4c fix typo
pick   9c8b7a6 Add login tests
fixup  3e2d1c0 oops forgot assert
```

Save, close — four embarrassing commits become two professional ones. This is the standard pre-PR ritual: develop in whatever messy increments help you think, then `rebase -i` the branch into the commits you'd want to *review*.

### Splitting a commit (the `edit` superpower)

Mark a commit `edit`; when the rebase stops there:

```bash
git reset HEAD~        # un-commit it; changes back in working tree
git add -p …           # stage and commit piece by piece (Module 02's craft)
git commit -m "First logical piece"
git add … && git commit -m "Second logical piece"
git rebase --continue
```

### `--autosquash` — cleanup that plans itself

While developing, mark fixes as fixes the moment you make them:

```bash
git commit --fixup a1b2c3d        # message becomes "fixup! Add login endpoint"
```

Then a single `git rebase -i --autosquash main` pre-arranges the todo list with every `fixup!` commit positioned and marked under its target. Develop fast, annotate intent, clean mechanically. (`git config --global rebase.autosquash true` makes every interactive rebase do this.)


[↑ Back to TOC](#table-of-contents)

## 5. Recovering from a botched rewrite

Same drill as Module 04, restated because mid-rebase panic is real:

```bash
git reflog                        # find the pre-rebase position…
git reset --hard HEAD@{5}         # …and put the branch back on it
```

💡 Even easier: `git rebase --abort` *during* a rebase, and `ORIG_HEAD` (Git sets it before any rebase/merge/reset) right after one — `git reset --hard ORIG_HEAD` undoes the whole operation.


[↑ Back to TOC](#table-of-contents)

## 6. Publishing rewritten history — force-push etiquette

You rebased a branch you'd already pushed (your own PR branch — allowed by the Golden Rule since no one builds on it). The remote now has the old commits; a normal push is rejected ("non-fast-forward"). The remote must be *told* to replace history:

```bash
git push --force-with-lease       # the ONLY force you should type
```

`--force-with-lease` overwrites the remote **only if it still points where your last fetch saw it**. If a teammate (or you, from another machine) pushed meanwhile, the push fails instead of vaporizing their commits — exactly the protection plain `--force` lacks. Etiquette summary:

| Branch | Rewrite? | Push after rewrite |
|--------|----------|--------------------|
| local only | freely | n/a |
| your own PR/feature branch | yes — expected before review | `--force-with-lease` |
| shared branch (`main`, `develop`) | **never** | server should refuse anyway (protected branches, Module 07/12) |

One wrinkle worth knowing: force-pushing a PR branch *during* review resets reviewers' context on some platforms — coordinate ("rebased, re-review from scratch" or push fixup commits during review and autosquash at the end).


[↑ Back to TOC](#table-of-contents)

## Summary

- Rewriting = replacing: new hashes, old commits orphaned-but-recoverable (reflog, `ORIG_HEAD`). The **Golden Rule**: never rewrite what others may have built on.
- `--amend` replaces the tip (message and/or staged content) — unpushed only.
- `rebase <base>` replays your commits onto a new base for linear, conflict-early integration; `--continue/--skip/--abort` drive it; merge remains the right tool for *shared* integration.
- `rebase -i` edits sequences: reword, reorder, squash/fixup, drop, `edit` to split; `--fixup` + `--autosquash` make cleanup mechanical. Standard ritual before opening a PR.
- Publish rewrites with `--force-with-lease` only, on branches that are yours alone.

**Next:** the [Module 09 lab](09-rewriting-history-lab.md) — transform a deliberately embarrassing history into a reviewable one, rebase across divergence, and verify the Golden Rule against your own protected forge. Then: advanced merging and cherry-picking.

[← Previous](08-tags-releases.md) · [Next module: Advanced Merging →](10-advanced-merging.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
