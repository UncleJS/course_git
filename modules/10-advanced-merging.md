# Module 10 — Advanced Merging & Cherry-picking

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](09-rewriting-history.md) · [Course home](../README.md) · [Lab](10-advanced-merging-lab.md) · [Next →](11-debugging-with-git.md)

> **Level:** Intermediate→Advanced · **Theory time:** ~60 min · **Lab time:** ~60 min

Module 05 taught the happy path of merging; this module covers the rest of the terrain: **cherry-picking** individual commits across branches (the backbone of release maintenance), **merge strategies and their options** (`-X ours`, `-X theirs`, rename detection), **`rerere`** (Git's memory for conflict resolutions), reverting *merge commits*, and the craft of resolving genuinely gnarly conflicts. This is the module that turns "I can merge" into "merges hold no fear".

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. Cherry-pick — one commit, transplanted](#1-cherry-pick--one-commit-transplanted)
  - [The legitimate uses](#the-legitimate-uses)
  - [The misuse](#the-misuse)
- [2. Strategies vs strategy options — `-s` vs `-X`](#2-strategies-vs-strategy-options---s-vs--x)
- [3. `rerere` — reuse recorded resolution](#3-rerere--reuse-recorded-resolution)
- [4. Reverting a merge — and the trap](#4-reverting-a-merge--and-the-trap)
- [5. The gnarly-conflict toolkit](#5-the-gnarly-conflict-toolkit)
  - [`git range-diff` — did the rework address the review?](#git-range-diff--did-the-rework-address-the-review)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Cherry-pick single commits and ranges, with provenance (`-x`), and know when *not* to cherry-pick.
2. Distinguish merge *strategies* from strategy *options*, and use `-X ours/theirs` correctly (they are not what most people think).
3. Enable and exploit `rerere` for repeated conflicts.
4. Revert a merge commit with `-m` — and explain the famous trap that follows.
5. Resolve hard conflicts with the full toolkit: `--ours/--theirs` checkouts, `log --merge`, `diff --check`, mergetools.
6. Compare patch-series versions with `range-diff`.


[↑ Back to TOC](#table-of-contents)

---

## 1. Cherry-pick — one commit, transplanted

`git cherry-pick <rev>` takes the *change introduced by* one commit and applies it as a **new commit** on your current branch:

```bash
git switch release/1.x
git cherry-pick 4f3a2b1            # apply that fix here
git cherry-pick -x 4f3a2b1         # …and append "(cherry picked from commit …)" to the message
git cherry-pick A..B               # a whole range (exclusive of A), in order
git cherry-pick --no-commit 4f3a2b1   # stage only; combine several before committing
```

Like everything since Module 09: the cherry-picked commit has a new parent → **new hash**. It's a sibling of the original, not the original.

```mermaid
gitGraph
    commit id: "m1"
    branch release-1x
    commit id: "r1"
    checkout main
    commit id: "m2"
    commit id: "FIX"
    checkout release-1x
    cherry-pick id: "FIX"
```

### The legitimate uses

- **Backporting**: a bug fixed on `main` also afflicts supported `release/1.x` → cherry-pick the fix (with `-x` so the trail is auditable). This is *the* mechanism behind every "supported versions" matrix you've ever seen.
- **Hotfix extraction**: one urgent commit from an unfinished feature branch needs to ship now.
- **Rescuing work** from a branch that won't merge (abandoned, conflicted beyond repair).

### The misuse

Cherry-picking as a *routine integration strategy* ("we just cherry-pick what we want into release") creates duplicate commits that make later merges hellish: Git sees X and X′ as unrelated commits whose identical changes then collide. Rule of thumb: **merge/rebase moves branches; cherry-pick moves exceptions.** If you cherry-pick from a branch you'll later merge, expect noise (though Git often resolves identical changes silently).

Conflicts during cherry-pick behave exactly like merge conflicts, with the same controls: resolve + `git cherry-pick --continue`, or `--abort`.


[↑ Back to TOC](#table-of-contents)

## 2. Strategies vs strategy options — `-s` vs `-X`

Two flags that look alike and differ enormously:

- **`-s <strategy>`** picks the merge *algorithm*. Default is `ort` (the modern rewrite of `recursive`; since Git 2.50 `-s recursive` is simply a synonym for `ort`) — you'll essentially never change this, with one exception below.
- **`-X <option>`** passes a tuning option *to* the strategy.

The two options everyone needs, and the precision everyone lacks:

```bash
git merge -X ours   feature     # CONFLICTING hunks resolve to OUR side; everything else merges normally
git merge -X theirs feature     # CONFLICTING hunks resolve to THEIR side; everything else merges normally
```

> ⚠️ **`-X ours` does not mean "ignore their changes."** Non-conflicting changes from the other branch still merge in fully. It only breaks *ties* in your favor. This distinction has burned many engineers.

Contrast with the strategy of a similar name:

```bash
git merge -s ours obsolete-branch   # take NONE of their changes; record a merge commit anyway
```

`-s ours` produces a merge commit whose tree is identical to your branch — pure bookkeeping: "this branch is hereby absorbed/declared dead; never offer its commits again." Useful for superseding abandoned lines of work without deleting them.

Other `-X` options that earn their keep:

| Option | Use |
|--------|-----|
| `-X ignore-space-change` / `-X ignore-all-space` | merge across reformatting (whitespace-only conflicts vanish) |
| `-X find-renames=40%` | loosen rename detection when files moved *and* changed heavily |
| `-X subtree=<dir>` | merging a project that lives in a subdirectory (Module 14 adjacency) |

💡 Octopus merges (`git merge b1 b2 b3` — one commit, 3 or more parents) exist, refuse to handle conflicts, and are mainly a curiosity outside kernel-style topic aggregation. Recognize them in `git log`; rarely make them.


[↑ Back to TOC](#table-of-contents)

## 3. `rerere` — reuse recorded resolution

The unglamorous superpower. Enable once, globally:

```bash
git config --global rerere.enabled true
```

From then on, every conflict you resolve is **remembered** (keyed by the conflict's content): hit *the same conflict* again and Git replays your resolution automatically, leaving you only to `git add` and continue. Where the same conflict recurs constantly:

- long-lived feature branches repeatedly rebased onto a moving `main` (same conflicts every rebase);
- repeatedly merging a maintenance branch into several targets;
- the "test merge, abort, redo for real later" pattern.

`git rerere diff` shows the resolution recorded so far for the current conflicts (as a diff against the conflicted state); `git rerere status` lists the files it's tracking. Recorded a *wrong* resolution? `git rerere forget <path>` drops it for that path, then `git checkout --conflict=merge <path>` restores the markers so you can re-resolve (and rerere records the new answer). Quiet, automatic, and the difference between dreading rebase #7 and not noticing it.


[↑ Back to TOC](#table-of-contents)

## 4. Reverting a merge — and the trap

Module 04's `revert` meets Module 05's merge commits. A merge has two parents, so an unqualified revert is ambiguous — you must name the **mainline** (the parent whose line you keep):

```bash
git revert -m 1 <merge-commit>     # undo the merge; parent #1 (the branch merged INTO) is mainline
```

This creates an inverse commit removing everything the merge brought in. Now the trap, famous enough to have a Linus-authored document about it:

> ⚠️ **After reverting a merge, re-merging the same branch later does nothing.** The branch's commits are still *in your history* (revert doesn't remove commits — it adds an inverse). Git sees them as already merged and brings in nothing. The fix when the work is finally wanted: **revert the revert** (restoring the changes), or rebase/recreate the branch as new commits before re-merging.

Worth internalizing before, not after, you revert a 400-file merge on `main`.


[↑ Back to TOC](#table-of-contents)

## 5. The gnarly-conflict toolkit

For the day a rebase touches the same refactored file 14 times. In rough order of reach:

```bash
git status                         # the canonical "what's unmerged" list
git log --merge -p -- <file>       # ONLY the commits, from both sides, that touched this file
git diff                           # remaining conflict regions (3-way format)
git checkout --ours  -- <path>     # take one side wholesale…
git checkout --theirs -- <path>    # …or the other (then git add)
git checkout --conflict=diff3 <file>  # re-create markers WITH the merge-base version shown
git diff --check                   # leftover markers / whitespace damage before committing
git merge --abort                  # the always-available exit
```

The `diff3` style — or its tidier variant `zdiff3` (Git 2.35+), which trims lines both sides share out of the conflict region — deserves promotion to default (`git config --global merge.conflictStyle zdiff3`; use `diff3` on older Git): it adds a `||||||| base` section showing what the line looked like *before either side touched it* — with ours/theirs/base visible, the correct resolution is usually obvious instead of guesswork.

⚠️ One asymmetry to tattoo somewhere: **during a rebase, "ours" and "theirs" swap intuitions** — "ours" is the branch you're rebasing *onto*, "theirs" is your own replayed commit. Read the markers' labels, not your assumptions.

For visual people, `git mergetool` launches any configured 3-way tool (VS Code, meld, vimdiff…) per conflicted file.

### `git range-diff` — did the rework address the review?

After a branch is rebased/reworked, `range-diff` compares the *two versions of the patch series* — which commits changed, how their diffs differ:

```bash
git range-diff main old-tip new-tip        # <base> <old-tip> <new-tip>
git range-diff old-tip...new-tip           # same idea, base worked out from the symmetric range
git range-diff github/feature...feature    # e.g. compare the pushed version with your rework
```

Reviewers use it to re-review only what changed between force-pushes; authors use it to sanity-check that a rebase changed *nothing* but parentage.


[↑ Back to TOC](#table-of-contents)

## Summary

- Cherry-pick transplants individual changes (new hashes!) — built for backports (`-x` for provenance) and hotfixes, not for routine integration.
- `-X ours/theirs` break conflict ties only — non-conflicting changes still merge; `-s ours` takes nothing and is for declaring branches absorbed.
- `rerere.enabled true` — set it today; recurring conflicts resolve themselves.
- Reverting a merge needs `-m 1`, and poisons re-merging that branch until you revert the revert.
- Hard conflicts: `zdiff3` markers, `log --merge`, side-wholesale checkouts, `diff --check`, `--abort` as the exit; mind the ours/theirs swap during rebase; `range-diff` audits reworked series.

**Next:** the [Module 10 lab](10-advanced-merging-lab.md) — run a real backport across release branches on both forges, watch `-X ours` *not* do what people think, and let rerere resolve a conflict for you. Then: Git as a debugging instrument.

[← Previous](09-rewriting-history.md) · [Next module: Debugging with Git →](11-debugging-with-git.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
