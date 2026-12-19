# Module 17 — Git Internals + Capstone

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](16-signing-security.md) · [Course home](../README.md) · [Lab](17-git-internals-capstone-lab.md)

> **Level:** Advanced · **Theory time:** ~75 min · **Lab time:** ~90 min (capstone)

The final module removes the last layer of mystery. Underneath every command you've learned sits a system of beautiful simplicity: a **content-addressed object database** with four object types, a thin layer of **refs** (you met them as branch pointer files in Module 05), and **the index**. Once you can read `.git/` like a floor plan and drive the plumbing commands directly, Git stops being a tool you operate and becomes a system you *understand* — and every weird error message starts decoding itself. Plus the working-tree multiplier (`git worktree`), the per-path rulebook (`.gitattributes`), and the capstone lab that ties the whole course together.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. The object database — four types, one rule](#1-the-object-database--four-types-one-rule)
- [2. Plumbing — driving the database directly](#2-plumbing--driving-the-database-directly)
- [3. A guided tour of `.git/`](#3-a-guided-tour-of-git)
- [4. Transfer, briefly: what push and fetch really move](#4-transfer-briefly-what-push-and-fetch-really-move)
- [5. Worktrees — one repo, many checkouts](#5-worktrees--one-repo-many-checkouts)
- [6. `.gitattributes` — the per-path rulebook](#6-gitattributes--the-per-path-rulebook)
- [7. Capstone — the course, end to end](#7-capstone--the-course-end-to-end)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Name the four object types and explain how they compose into history.
2. Read and write the object database directly with plumbing (`cat-file`, `hash-object`, `ls-tree`, `write-tree`, `commit-tree`).
3. Build a commit *without ever running `git add` or `git commit`* — and understand why that's possible.
4. Tour `.git/` and explain every entry; explain refs, HEAD, and packfiles concretely.
5. Use `git worktree` for parallel checkouts and `.gitattributes` for per-path behavior.
6. (Capstone) operate the full course toolkit end to end on both platforms.


[↑ Back to TOC](#table-of-contents)

---

## 1. The object database — four types, one rule

Everything Git stores lives in `.git/objects/` under one rule: **an object's name is the SHA-1 hash of its content** (type + size + bytes). Content-addressing is the masterstroke from Module 01, now concrete: identical content → identical name → stored once; any corruption → wrong hash → detected instantly.

The four types:

| Type | Contains | Models |
|------|----------|--------|
| **blob** | raw file bytes — no filename, no mode, nothing else | file *content* |
| **tree** | list of (mode, type, hash, name) entries | a directory |
| **commit** | tree hash + parent hash(es) + author/committer + message | a snapshot in context |
| **tag** | object hash + tagger + message (+ signature) | an annotated tag (Module 08) |

```mermaid
flowchart TD
    C2["commit 9c4d<br/>'Add docs'"] -->|parent| C1["commit 1f7c<br/>'Initial'"]
    C2 -->|tree| T2["tree b8e2"]
    C1 -->|tree| T1["tree a3f9"]
    T2 --> B1["blob e69d<br/>(app.js)"]
    T2 --> T3["tree c7d1<br/>(docs/)"]
    T3 --> B2["blob 8ab4<br/>(guide.md)"]
    T1 --> B1
```

Read the diagram closely — three deep truths are drawn in it:

- **A commit is one pointer to one tree** (plus parents and metadata). "Snapshot" was never a metaphor.
- **Unchanged content is shared**, not copied: both commits' trees point at the *same* blob `e69d` for the unchanged `app.js`. Cheap snapshots, explained.
- **Filenames live in trees, not blobs.** A blob is anonymous content; the tree entry gives it a name and mode. This is why Git detects renames *heuristically* (same/similar blob, different tree entry) rather than recording them.

And the keystone you've been promised since Module 02: a commit's hash covers its tree and its parents — whose hashes cover *their* trees and parents — so **one hash authenticates an entire history**. Hash-chaining is why rewrites cascade (Module 09), why signatures on one commit protect everything beneath it (Module 16), and why the mirror in Lab 01 could be trusted byte-for-byte.


[↑ Back to TOC](#table-of-contents)

## 2. Plumbing — driving the database directly

Git's commands split into **porcelain** (the user interface: `commit`, `merge`, `log`…) and **plumbing** (the database primitives porcelain is built from). The inspection set:

```bash
git cat-file -t <oid>          # what type is this object?
git cat-file -p <oid>          # pretty-print it (any type)
git ls-tree HEAD               # the root tree's entries
git ls-tree -r HEAD            # recursive — every file in the snapshot
git rev-parse HEAD~2           # resolve ANY revision expression to a full oid
git ls-files -s                # the INDEX's contents (mode, oid, stage, path)
```

`cat-file -p` walking a real commit is the best ten minutes of Git education there is:

```bash
git cat-file -p HEAD           # tree <hash>, parent <hash>, author, committer, message
git cat-file -p HEAD^{tree}    # the entries of that tree
git cat-file -p <blob-oid>     # the file content itself
```

…and the *writing* set, with which the lab builds a commit out of raw parts:

```bash
echo "hello" | git hash-object -w --stdin    # write a blob; print its oid
git update-index --add --cacheinfo 100644,<oid>,greeting.txt   # put it in the index
git write-tree                                # serialize the index as a tree object
git commit-tree <tree-oid> -p <parent-oid> -m "msg"   # wrap it in a commit
git update-ref refs/heads/main <commit-oid>   # move the branch — by hand
```

That five-line sequence **is** `git add` + `git commit`. (The one difference: `git add` hashes a file from your working tree, `git hash-object -w <file>`, where the demo pipes text in with `--stdin`.) There is no other machinery. Porcelain is convenience over exactly this.


[↑ Back to TOC](#table-of-contents)

## 3. A guided tour of `.git/`

```
.git/
├── HEAD              # "ref: refs/heads/main" — which branch you're on (Module 05)
├── config            # repo-local configuration: remotes, hooks path, …
├── index             # the staging area: binary list of (path, mode, blob oid)
├── objects/
│   ├── e6/9de29…     # loose objects: first 2 hash chars = directory
│   ├── pack/         # packfiles + .idx — compressed history (Module 15's gc)
│   └── info/
├── refs/
│   ├── heads/main    # branches: 41-byte files (you read one in Lab 05)
│   ├── tags/v1.0.0   # tags
│   └── remotes/github/main   # remote-tracking refs (Module 06)
├── packed-refs       # old/many refs, consolidated into one file
├── logs/             # ← the reflog lives here (Module 04) — per-ref journals
├── hooks/            # Module 12
└── info/exclude      # untracked .gitignore-style rules (never committed)
```

Connections worth pausing on:

- **The index is a flat list, not a mini-filesystem** — `git ls-files -s` shows it raw. "Staging a file" = writing its blob and updating this list (which is why `add` already creates objects — Lab 11's `fsck` exhumed one).
- **Refs are the entire "branch" feature.** `refs/heads/*`, `refs/tags/*`, `refs/remotes/*` — same 41-byte mechanism, different namespaces and update rules. `packed-refs` is just the bulk-storage variant.
- **Packfiles** store objects as **deltas against similar objects** with an `.idx` for random access — the one place deltas exist in Git: inside packfiles, both on disk and in the packs that push and fetch send over the network. Loose objects are always whole. That reconciles Module 01's "snapshots, not deltas" (the data model) with how the bytes are actually stored. `git verify-pack -v` (lab) shows the delta chains explicitly.
- The **reflog** (`logs/`) is literally a text journal per ref — open it in an editor and Module 04's safety net demystifies completely.


[↑ Back to TOC](#table-of-contents)

## 4. Transfer, briefly: what push and fetch really move

With the object model in hand, network operations decode themselves: push and fetch are **set-reconciliation over object graphs**. The two ends compare refs ("my `main` is at X; yours is at Y"), compute which objects one side lacks (the reachability walk), and ship exactly those as a packfile; then refs update. Everything you learned in Module 06 — fast-forward rules, rejected pushes, `--force-with-lease` — is policy about *when a ref may move*; the object transfer itself is mechanical and identical on GitHub, Forgejo, or a USB stick (`git bundle`, for the curious).


[↑ Back to TOC](#table-of-contents)

## 5. Worktrees — one repo, many checkouts

The classic bind: you're on a feature branch with a dirty tree, and an urgent fix is needed on `main` *now*. Stash (Module 04) works; **worktrees** are cleaner — additional working trees backed by the *same* repository:

```bash
git worktree add ../hotfix-wt main      # second checkout, sharing .git
cd ../hotfix-wt                          # fix, commit, push from here
cd - && git worktree remove ../hotfix-wt
git worktree list
```

This assumes `main` isn't checked out anywhere else: run from your feature branch, it works; if your main working tree *is* on `main`, `worktree add` refuses (`'main' is already used by worktree at …`). Create a branch for the fix instead: `git worktree add -b hotfix ../hotfix-wt main`.

One object database, one set of refs, several independent working trees + indexes (each on a *different* branch — Git enforces that). No stash juggling, no second clone eating disk, instant context switches. Long-running builds, side-by-side version comparison, reviewing a PR while your own work stays open — worktrees are the answer. (Mechanism, if you peek: the linked worktree's `.git` is a *file* pointing back into the main repo's `.git/worktrees/<name>/`.)


[↑ Back to TOC](#table-of-contents)

## 6. `.gitattributes` — the per-path rulebook

You met it as LFS's home (Module 15); it's the general mechanism for *per-path* behaviors, committed and shared like `.gitignore`:

```gitattributes
# normalize line endings (the cross-platform CRLF peace treaty)
*.sh    text eol=lf

# never diff/merge as text
*.png   binary

# Module 15
*.psd   filter=lfs diff=lfs merge=lfs -text

# smarter hunk headers per language driver
*.md    diff=markdown

# don't clutter reviews with lockfile diffs
package-lock.json -diff

# excluded from `git archive` tarballs
docs/internal/ export-ignore

# custom merge driver per path (define in config)
*.sql   merge=ours
```

Comments in `.gitattributes` must be on their own line: Git reads `# …` after a rule as more attribute names and warns `is not a valid attribute name`, so each comment above sits above its rule.

Highest-leverage uses: **line-ending normalization** (`text eol=`— ends the CRLF wars), **binary marking** (prevents "merged" corrupted images), **diff drivers** (better hunks for your language), and `export-ignore` (release archives without internal files — pairs with Module 08).


[↑ Back to TOC](#table-of-contents)

## 7. Capstone — the course, end to end

The [capstone lab](17-git-internals-capstone-lab.md) has two acts:

1. **Act I — Internals safari:** build a commit from raw plumbing (no `add`, no `commit`), watch objects appear in `.git/objects/`, read packfile deltas, and move a branch with `update-ref` — then verify porcelain agrees with everything you did.
2. **Act II — The full workflow, solo:** a mini-project taken from `init` to a signed, CI-verified, released `v1.0.0` on **both** platforms — exercising branching, PRs with review, protection, hooks, signing, and release automation. A checklist, not a script: by now you don't need the commands spelled out.


[↑ Back to TOC](#table-of-contents)

## Summary

- Four objects (blob/tree/commit/tag), one rule (name = hash of content): snapshots with structural sharing, tamper-evident by construction, one hash authenticating a whole history.
- Plumbing is the real interface: `cat-file`/`ls-tree` to read; `hash-object`/`update-index`/`write-tree`/`commit-tree`/`update-ref` compose into `add`+`commit`. Porcelain is convenience.
- `.git/` decodes completely: index (flat staged list), refs (41-byte pointers in namespaces), packfiles (delta-compressed storage), logs (the reflog, in plain text).
- Push/fetch = compute missing objects, ship a pack, move refs per policy.
- `git worktree` multiplies checkouts without stash-juggling; `.gitattributes` sets per-path law (line endings, binary, LFS, diff/merge drivers, export-ignore).

**Finish line:** the [capstone lab](17-git-internals-capstone-lab.md). Then you're done — go re-read your own Lab 02 commits with `cat-file -p` and smile at how far you've come.

[← Previous](16-signing-security.md) · [Course home](../README.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
