# Module 03 — Inspecting History

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](02-git-fundamentals.md) · [Course home](../README.md) · [Lab](03-inspecting-history-lab.md) · [Next →](04-undoing-things.md)

> **Level:** Beginner · **Theory time:** ~50 min · **Lab time:** ~45 min

A version control system is only as useful as your ability to *ask it questions*. This module turns `git log`, `git diff`, `git show`, and `git blame` into a fluent interrogation toolkit, and — just as importantly — teaches **revision syntax**: the little language (`HEAD~2`, `main..feature`, `@{yesterday}`) by which every Git command lets you point at commits. You'll use that language daily for the rest of the course and your career.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. `git log` — the history browser](#1-git-log--the-history-browser)
  - [The three flags you'll type forever](#the-three-flags-youll-type-forever)
  - [Detail and statistics](#detail-and-statistics)
  - [Filtering — history as a database query](#filtering--history-as-a-database-query)
- [2. Revision syntax — pointing at commits](#2-revision-syntax--pointing-at-commits)
  - [Anchors](#anchors)
  - [Walking backwards](#walking-backwards)
  - [Ranges — sets of commits](#ranges--sets-of-commits)
  - [Time machines and search](#time-machines-and-search)
- [3. `git diff` — comparing any two states](#3-git-diff--comparing-any-two-states)
  - [Reading a hunk header](#reading-a-hunk-header)
- [4. `git show` — one object, fully](#4-git-show--one-object-fully)
- [5. `git blame` — line-level archaeology](#5-git-blame--line-level-archaeology)
  - [`git shortlog` — the wide-angle lens](#git-shortlog--the-wide-angle-lens)
- [6. The same questions, in the forges](#6-the-same-questions-in-the-forges)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Read and shape `git log` output: formats, graph view, and filters by author, date, message, and path.
2. Name any commit using relative (`~`, `^`), range (`..`, `...`), reflog (`@{...}`), and search (`:/`) syntax.
3. Choose the right `diff` for any pair of project states.
4. Inspect a single commit, tag, or file-at-a-revision with `git show`.
5. Run line-level archaeology with `git blame` and per-author summaries with `shortlog`.


[↑ Back to TOC](#table-of-contents)

---

## 1. `git log` — the history browser

Bare `git log` lists commits reachable from `HEAD`, newest first: hash, author, date, message. Useful, verbose. Real fluency comes from shaping the output.

### The three flags you'll type forever

```bash
git log --oneline          # one line per commit: short hash + subject
git log --graph            # ASCII drawing of the commit graph
git log --all              # include ALL branches, not just the current one
```

Combined — `git log --oneline --graph --all` — they produce the course's standard "where am I, what exists" view. Alias it now and thank yourself later:

```bash
git config --global alias.lg "log --oneline --graph --all --decorate"
```

(`--decorate`, default in recent Git, labels commits with the branch and tag names pointing at them.)

### Detail and statistics

| Flag | Adds |
|------|------|
| `-p` | the full patch (diff) of each commit — history as a stream of changes |
| `--stat` | per-file insertion/deletion counts — the shape of each change |
| `-n <N>` / `-5` | limit to N commits |
| `--pretty=format:"..."` | custom output (`%h` hash, `%an` author, `%ar` relative date, `%s` subject) |

### Filtering — history as a database query

```bash
git log --author="ada"               # by author (regex on name/email)
git log --since="2 weeks ago"        # by date; also --until, --before, --after
git log --grep="login"               # by commit message text
git log -- src/auth/                 # only commits touching a path
git log --follow -- src/auth/login.js  # path history THROUGH renames
git log --no-merges                  # hide merge commits
```

Filters combine (AND semantics): `git log --author=ada --since=2024-01-01 -- src/` answers "what did Ada change in `src/` this year?" — a question that takes a meeting to answer without version control. The `--` separates revisions from paths; you need it whenever a path could be mistaken for a branch name (and it's good hygiene always).

> 💡 Two content-based filters, `-S` (string add/remove) and `-G` (regex in the patch) — the "pickaxe" — are so powerful for debugging they get their own treatment in Module 11.


[↑ Back to TOC](#table-of-contents)

## 2. Revision syntax — pointing at commits

Every command in this module (and most in Git) accepts a *revision*. The full grammar lives in `git help revisions`; the working subset:

### Anchors

| Syntax | Means |
|--------|-------|
| `a1b2c3d` | a commit by (abbreviated) hash — any unambiguous prefix works |
| `main`, `feature/login` | the commit at the tip of a branch |
| `v2.1.0` | the commit a tag points to |
| `HEAD` (alias `@`) | the commit you have checked out, right now |

### Walking backwards

| Syntax | Means |
|--------|-------|
| `HEAD~` or `HEAD~1` | first parent of HEAD |
| `HEAD~3` | first parent, three generations back |
| `HEAD^` | also the first parent |
| `HEAD^2` | the **second parent** — only merge commits have one |

`~N` walks *generations along first parents*; `^N` selects *among the parents of one commit*. They compose: `HEAD~2^2~1` is a perfectly legal (if rude) address. Until merges enter the picture in Module 05, `~` is all you need.

```mermaid
gitGraph
    commit id: "A (HEAD~3)"
    commit id: "B (HEAD~2)"
    branch feature
    commit id: "X (HEAD^2)"
    checkout main
    commit id: "C (HEAD~1)"
    merge feature id: "M (HEAD)"
```

In the graph above, `M` is a merge: `M^1` is `C` (the branch you were on), `M^2` is `X` (the branch merged in), `M~2` is `B` (two first-parent steps: M→C→B).

### Ranges — sets of commits

| Syntax | Means |
|--------|-------|
| `A..B` | commits reachable from B **but not** from A ("what's in B that A lacks") |
| `A...B` | in A or B but **not both** (symmetric difference) |

`main..feature` — "what would merging `feature` bring in?" — may be the single most useful range in collaborative work; `origin/main..main` — "what am I about to push?" — is its sibling (Module 06).

### Time machines and search

| Syntax | Means |
|--------|-------|
| `main@{yesterday}`, `HEAD@{2}` | where that ref pointed *then* — powered by the reflog (Module 04) |
| `:/fix login` | the youngest commit whose message matches the text |
| `HEAD:src/app.js` | not a commit — *that file's content* at that commit (feed it to `git show`) |


[↑ Back to TOC](#table-of-contents)

## 3. `git diff` — comparing any two states

Module 02 introduced the three-tree diffs; the general form compares *any two commits*:

```bash
git diff main feature          # what differs between the two branch tips
git diff HEAD~3 HEAD           # what the last three commits changed in total
git diff v1.0 v2.0 -- src/     # between releases, limited to a path
git diff HEAD~ HEAD --stat     # just the shape, not the content
```

Refinements that earn their keep:

- `--word-diff` — highlights changed *words* inline instead of whole lines; transformative for prose, JSON, and long lines.
- `-w` — ignore whitespace changes; unmasks "what really changed" in a reformatting commit.
- `--name-only` / `--name-status` — just the file list (the latter with A/M/D status letters); ideal for scripting.
- `git diff A...B` (three dots) — special diff semantics: B versus the *common ancestor* of A and B, i.e. "what did B's line of work change, ignoring what happened on A meanwhile". This is exactly the diff a pull request shows (Module 07).

### Reading a hunk header

```
@@ -34,6 +34,8 @@ function validateLogin() {
```

"Starting at line 34 for 6 lines in the old file; line 34 for 8 lines in the new" — and Git shows the enclosing function after the `@@` for orientation. Lines prefixed `-` were removed, `+` added, unprefixed are context.


[↑ Back to TOC](#table-of-contents)

## 4. `git show` — one object, fully

`git show <rev>` displays a commit's metadata *and* its patch — the "open this commit" command:

```bash
git show                       # the commit at HEAD
git show HEAD~2                # two commits ago
git show v1.0                  # a tag (annotated tags show the tag message too)
git show --stat :/login        # youngest commit mentioning "login", stats only
git show HEAD~5:src/app.js     # the FILE CONTENT at that revision
```

That last form — `rev:path` — is the time machine for single files: read (or redirect to a file) any version of anything without touching your working tree.


[↑ Back to TOC](#table-of-contents)

## 5. `git blame` — line-level archaeology

```bash
git blame src/auth/login.js
```

Each line of the file, annotated with the commit, author, and date that last changed it. Crucial reframing: blame is not about *blame* — it's about **finding the commit whose message explains the line**. The workflow is: `blame` → note the hash → `git show <hash>` → read the why.

Sharpen it:

```bash
git blame -L 40,60 src/auth/login.js   # only lines 40–60
git blame -w src/auth/login.js         # ignore whitespace-only changes
git blame -C src/auth/login.js         # follow code COPIED from other files
```

`-w -C` together see through the two great blame-confusers: reformatting commits and code moves. (Deeper variants — `-C -C -C`, line-range history with `log -L` — are in Module 11.)

When a line's last change is a trivial commit ("fix typo"), re-run blame *starting before that commit*:

```bash
git blame HEAD~1 -- src/auth/login.js   # blame as of one commit earlier
```

### `git shortlog` — the wide-angle lens

```bash
git shortlog -sn          # commit count per author, sorted
git shortlog -sn --since="1 month ago"
```

The quickest answer to "who works on this project, and how much?" — the CLI version of the contributor graphs both GitHub and Forgejo render.


[↑ Back to TOC](#table-of-contents)

## 6. The same questions, in the forges

Everything in this module exists in both platforms' web UIs, because they're frontends over the same data:

| CLI | GitHub | Forgejo |
|-----|--------|---------|
| `git log` | repo → Commits | repo → Commits |
| `git show <hash>` | click a commit | click a commit |
| `git blame` | file view → Blame | file view → Blame |
| `git diff A...B` (three dots: changes on B since it diverged from A) | `/compare/A...B` page | repo → Compare |
| `git shortlog -sn` | Insights → Contributors | Activity page |

The lab makes you answer the same question both ways — CLI and web — on both platforms, until the equivalence is boring. Boring is the goal.


[↑ Back to TOC](#table-of-contents)

## Summary

- `git log --oneline --graph --all` is home base; filters (`--author`, `--since`, `--grep`, `-- <path>`, `--follow`) turn history into a queryable database.
- Revision syntax: hashes/branches/tags/`HEAD` anchor; `~` walks first parents, `^N` picks parents of merges; `A..B` and `A...B` describe sets; `@{...}`, `:/text`, and `rev:path` cover time, search, and file content.
- `git diff` compares any two trees/commits; `--staged`, `--word-diff`, `-w`, `--stat`, and three-dot `A...B` each answer a distinct question.
- `git show` opens one commit (or tag, or `rev:path` file version) fully.
- `git blame` (with `-w -C`, line ranges, and re-anchoring to older revisions) finds the commit that *explains* a line; `shortlog -sn` summarizes authorship.

**Next:** the [Module 03 lab](03-inspecting-history-lab.md) — interrogating a real history on CLI, GitHub, and Forgejo. Then Module 04: undoing things safely.

[← Previous](02-git-fundamentals.md) · [Next module: Undoing Things →](04-undoing-things.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
