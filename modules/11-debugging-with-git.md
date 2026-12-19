# Module 11 — Debugging with Git

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](10-advanced-merging.md) · [Course home](../README.md) · [Lab](11-debugging-with-git-lab.md) · [Next →](12-hooks-automation.md)

> **Level:** Advanced · **Theory time:** ~55 min · **Lab time:** ~60 min

History isn't just a record — it's a **debugging instrument**. When something is broken and you don't know why, the question "when did this *start* being broken?" is often easier to answer than "what's wrong?", and the answer usually hands you the cause. This module weaponizes history: `git bisect` (binary search over commits — automatable), the pickaxe (`log -S`/`-G` — search what *changed*, not what *is*), line-range history (`log -L`), deep `blame`, `git grep` across revisions, and the last-resort object archaeology of `fsck`.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. `git bisect` — binary search over history](#1-git-bisect--binary-search-over-history)
  - [`git bisect run` — hands off entirely](#git-bisect-run--hands-off-entirely)
- [2. The pickaxe — search what *changed*](#2-the-pickaxe--search-what-changed)
- [3. Line-range history — `log -L`](#3-line-range-history--log--l)
- [4. Deep blame and `git grep`](#4-deep-blame-and-git-grep)
  - [Blame's heavy artillery](#blames-heavy-artillery)
  - [`git grep` — search any snapshot](#git-grep--search-any-snapshot)
- [5. `fsck` — when even reflog fails](#5-fsck--when-even-reflog-fails)
- [6. The debugging decision tree](#6-the-debugging-decision-tree)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Run a manual bisect session and interpret its verdict.
2. Fully automate bisection with `git bisect run` and an exit-code-correct test script.
3. Find when a string or pattern entered/left the codebase with `-S` and `-G`, and the difference between them.
4. Trace the evolution of a specific function or line range with `log -L`.
5. Use blame's heavy artillery (`-w`, `-C` levels, `--ignore-rev`) and `git grep` at arbitrary revisions.
6. Recover unreachable work with `fsck --lost-found`.


[↑ Back to TOC](#table-of-contents)

---

## 1. `git bisect` — binary search over history

The setup: today's build is broken; you're sure the release from three weeks ago (500 commits back) was fine. Reading 500 diffs is absurd. But you don't need to: **commits are ordered, and "broken" has a boundary.** Binary search finds the first bad commit in ~⌈log₂ 500⌉ ≈ 9 tests.

```bash
git bisect start
git bisect bad                 # current commit is broken
git bisect good v2.3.0         # this old tag was fine
# Git checks out the midpoint commit (detached HEAD — Module 05's inspection mode)
#   …you test (run the app, run one test, eyeball the bug)…
git bisect good                #   this midpoint works → bug is in the newer half
#   …Git checks out the next midpoint; repeat…
git bisect bad                 #   broken → bug is in the older half
# …a few rounds later:
# "a1b2c3d is the first bad commit"  + its full metadata
git bisect reset               # ALWAYS: return to where you started
```

What the verdict buys you: the first bad commit's diff is usually small, its message states intent, its author knows context. You've converted "somewhere in 500 commits" into "this 40-line change" — the debugging equivalent of a search warrant.

```mermaid
flowchart LR
    A["good<br/>(v2.3.0)"] --- B["?"] --- C["?"] --- D["?"] --- E["bad<br/>(HEAD)"]
    F["test the midpoint:<br/>good → search right half<br/>bad → search left half"]
```

Practical craft:

- `git bisect skip` when a commit won't build *for unrelated reasons* — Git picks a nearby commit instead.
- Mislabeled a step? `git bisect log > session.txt`, edit out the wrong line, `git bisect replay session.txt` — no need to start over.
- The terms are arbitrary: hunting a *fix* instead of a break? `git bisect start --term-new=fixed --term-old=broken`.
- Bisect works on **any** detectable property: a perf regression (run a benchmark), a flaky test's introduction, a byte-size jump in an artifact, a visual glitch. "Testable predicate over a checkout" is the only requirement.

### `git bisect run` — hands off entirely

If the test is scriptable, the whole hunt is one command:

```bash
git bisect start HEAD v2.3.0           # bad and good, in one line
git bisect run ./test-for-bug.sh       # Git drives the entire search
```

The script's **exit code** is the verdict for each candidate commit:

| Exit code | Meaning |
|-----------|---------|
| `0` | good |
| `1–124, 126, 127` | bad |
| `125` | skip (can't test this commit) |
| `≥128` | abort the bisect |

```bash
#!/usr/bin/env bash
# test-for-bug.sh — exit 0 if this checkout is good, 1 if it exhibits the bug
make -s build || exit 125          # unbuildable ≠ bad — skip it
./app --self-check | grep -q "OK" || exit 1
exit 0
```

Bisect run turns an afternoon of detective work into a coffee break — over hundreds of commits it tests a dozen. This single feature justifies disciplined, *always-buildable* commits (Module 09's history hygiene): a history where every commit compiles is a history bisect can traverse without `skip` detours.


[↑ Back to TOC](#table-of-contents)

## 2. The pickaxe — search what *changed*

`git grep` (§4) searches *a snapshot*; the pickaxe searches *the diffs* — when did this string appear or disappear?

```bash
git log -S "MAX_RETRIES" --oneline             # commits where the COUNT of this string changed
git log -G "retry\(.*timeout" --oneline        # commits whose diff MATCHES this regex
git log -S "validateToken" -p -- src/auth/     # show those diffs, limited to a path
git log -S "secretAccessKey" --all             # search EVERY branch (leak hunting)
```

The `-S`/`-G` distinction is precise and worth owning:

- **`-S <string>`** finds commits where the *number of occurrences* changed — i.e. the string was truly added or removed. A commit that merely *moved* the line within a file doesn't match. Perfect for "when was this function introduced/deleted?"
- **`-G <regex>`** finds commits whose *patch text* matches — including pure moves and edits near the pattern. Noisier, but catches refactors `-S` ignores, and it's the one that takes a real regex.

Pickaxe answers the questions that haunt code review archaeology: when did this config key appear? who deleted the rate limiter? did this API key *ever* exist in any branch? (That last one — `-S … --all` — is step one of every leak investigation, Module 16.)


[↑ Back to TOC](#table-of-contents)

## 3. Line-range history — `log -L`

Blame shows the *last* change to a line; `-L` shows **every** change to a region, as a chronological patch series:

```bash
git log -L 15,40:src/auth/login.js        # full history of lines 15–40
git log -L :validateToken:src/auth/login.js   # by FUNCTION NAME — Git finds its boundaries
```

The function form tracks the function even as it grows, shrinks, and drifts within the file. For "how did this gnarly function get this way?", `log -L :func:file` is the single best answer Git offers — each step shows the function's diff with its commit message attached.


[↑ Back to TOC](#table-of-contents)

## 4. Deep blame and `git grep`

### Blame's heavy artillery

```bash
git blame -w src/app.js                  # ignore whitespace-only changes
git blame -w -C src/app.js               # ALSO detect lines COPIED/MOVED within/from other files…
git blame -w -C -C src/app.js            # …try harder (commit that created the file)
git blame -w -C -C -C src/app.js         # …maximum effort (any commit) — slow, thorough
git blame --ignore-rev a1b2c3d src/app.js          # see through a known noise commit
git blame --ignore-revs-file .git-blame-ignore-revs src/app.js   # a whole list of noise commits
git config blame.ignoreRevsFile .git-blame-ignore-revs   # make that list the default for every blame
```

The last two are a team-level convention both GitHub and Forgejo honor: commit a `.git-blame-ignore-revs` file listing the hashes of mass-reformatting commits ("ran prettier on everything"), and blame looks *through* them — the forge UI automatically, the CLI once each clone sets `blame.ignoreRevsFile` (or passes `--ignore-revs-file`) — to the meaningful changes beneath.

### `git grep` — search any snapshot

```bash
git grep -n "TODO" -- '*.js'             # working tree, tracked files only, line numbers
git grep -n "TODO" v1.0 -- '*.js'        # the same search AT AN OLD RELEASE
git grep -c "deprecated" $(git rev-list v1.0..v2.0 -- src/) | sort -t: -k3 -n   # trend over a range (output is rev:path:count)
git grep -e "retry" --and -e "timeout"   # boolean combinations
```

It's faster than external grep (without a revision it searches the **tracked files in your working tree**, skipping untracked junk by construction; with a revision it reads that snapshot straight from the object store) and — the unique trick — it searches **any revision without checking it out**. "Did v1.0 contain this string?" is one command, not a stash-checkout-grep-return dance.


[↑ Back to TOC](#table-of-contents)

## 5. `fsck` — when even reflog fails

Module 04 ended with reflog as the safety net; `git fsck` is the net under the net. It scans the **object database itself** for objects unreachable from any ref:

```bash
git fsck --lost-found
# dangling commit 9c4d7b0…   → written to .git/lost-found/commit/
# dangling blob   1e5f3a9…   → content that was staged but never committed!
git show 9c4d7b0                          # inspect a dangling commit
git branch rescued 9c4d7b0                # anchor it
```

Reflogs matter here: a plain `git fsck` counts anything a reflog still mentions as reachable, so the commit you just lost (which HEAD's reflog remembers) is *not* reported as dangling. `--lost-found` switches that off for you (it implies `--no-reflogs`); without it, add `--no-reflogs` yourself so only refs (branches, tags, remote-tracking branches) and the index count.

When does reflog miss but fsck hit? Expired reflog entries, **deleted branches** (their reflog dies with them), rebase orphans after `reflog expire`, and — the surprising one — **blobs from `git add`** that were never committed: staging writes objects, so even *staged-then-discarded* work can sometimes be exhumed (`git fsck` + `git show <blob>`). It's grim archaeology — no messages, no structure, just objects — but it has saved careers.


[↑ Back to TOC](#table-of-contents)

## 6. The debugging decision tree

```mermaid
flowchart TD
    Q{"What do you know?"}
    Q -->|"it worked before"| B["git bisect (run)<br/>find the first bad commit"]
    Q -->|"a string/function is involved"| P["pickaxe: log -S/-G<br/>when did it change?"]
    Q -->|"these exact lines look wrong"| L["git log -L / blame -w -C<br/>how did they get this way?"]
    Q -->|"something existed somewhere"| G["git grep <rev> / log -S --all<br/>find it across space and time"]
    Q -->|"work is just GONE"| R["reflog → fsck --lost-found"]
    B --> X["read the guilty commit:<br/>diff + message + author"]
    P --> X
    L --> X
```

Every path ends the same way: a *commit* — diff, message, author — because in a well-kept history, the commit is the unit of explanation. Which is the quiet moral of the module: the debugging power you get *out* of history equals the discipline you put *in* (small commits, real messages, always-buildable — Modules 02 and 09).


[↑ Back to TOC](#table-of-contents)

## Summary

- Bisect = binary search for the first bad commit: `start`/`bad`/`good`, `skip` for unbuildables, `log`/`replay` to fix mistakes, `reset` to leave. ~log₂(N) tests for N commits.
- `bisect run <script>` automates it completely — exit 0 good, 1 bad, 125 skip. Buildable commits make history bisectable.
- Pickaxe: `-S` = occurrence count changed (true add/remove), `-G` = patch matches regex (includes moves); `--all` sweeps every branch.
- `log -L start,end:file` / `log -L :func:file` = full evolution of a region/function; blame `-w -C…`, `--ignore-rev`, and `.git-blame-ignore-revs` see through noise.
- `git grep <rev>` searches any snapshot without checkout; `fsck --lost-found` exhumes objects even the reflog forgot.

**Next:** in the [Module 11 lab](11-debugging-with-git-lab.md) you'll plant a bug in a 40-commit history and let `bisect run` convict it automatically. Then the course goes server-side: hooks and automation.

[← Previous](10-advanced-merging.md) · [Next module: Hooks & Automation →](12-hooks-automation.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
