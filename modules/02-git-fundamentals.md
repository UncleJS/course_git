# Module 02 — Git Fundamentals

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](01-why-version-control.md) · [Course home](../README.md) · [Lab](02-git-fundamentals-lab.md) · [Next →](03-inspecting-history.md)

> **Level:** Beginner · **Theory time:** ~60 min · **Lab time:** ~60 min

This is the most important module in the course. Git's day-to-day commands — `add`, `commit`, `status`, `diff` — all make perfect sense *once you hold the right mental model*, and remain confusing forever if you don't. That model is **the three trees**: the working tree, the index (staging area), and HEAD. Invest the hour here and Modules 03–17 will feel like consequences instead of trivia.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. Creating a repository](#1-creating-a-repository)
- [2. The three trees — Git's core mental model](#2-the-three-trees--gits-core-mental-model)
- [3. Committing](#3-committing)
- [4. Ignoring files — `.gitignore`](#4-ignoring-files--gitignore)
- [5. Moving and removing tracked files](#5-moving-and-removing-tracked-files)
- [6. A complete first-session, annotated](#6-a-complete-first-session-annotated)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Create a repository and explain what `git init` actually puts on disk.
2. Draw the three trees and trace how `add` and `commit` move content between them.
3. Read every section of `git status` output and know the command that affects each.
4. Write good commit messages and explain what a commit object contains.
5. Keep noise out of the repository with `.gitignore`, and untrack files committed by mistake.
6. Track file renames and deletions properly.


[↑ Table of Contents](#table-of-contents)

---

## 1. Creating a repository

A Git repository is born with one command, run inside any directory:

```bash
git init
```

The entire effect is the creation of a hidden directory, `.git/`, which *is* the repository — the object database, the branch pointers, the configuration. Everything else in your directory is just files; Git calls that surrounding area the **working tree**. Two immediate consequences:

- Deleting `.git/` un-versions the project completely (the files remain, the *history* is gone).
- Moving or copying the whole directory moves the whole repository — history travels with it, no server involved.

Run `git status` immediately after `init` and Git tells you: you're on branch `main` (because of the `init.defaultBranch` you set in Module 00), there are no commits yet, and any files present are **untracked** — visible to Git but not yet under version control. Git never starts tracking a file by itself; *you* promote files explicitly. This is a feature: build artifacts, logs, and secrets stay out unless invited.


[↑ Table of Contents](#table-of-contents)

## 2. The three trees — Git's core mental model

Git manages three distinct snapshots of your project at all times. Two of them live in `.git/`, one is your visible directory:

| Tree | What it is | Where |
|------|-----------|-------|
| **Working tree** | The files you see and edit. Your sandbox. | your directory |
| **Index** (staging area) | The *proposed next commit* — a complete snapshot you assemble before committing. | `.git/index` |
| **HEAD** | The snapshot of the *last commit* on the current branch — the project's last recorded state. | `.git/` objects + refs |

The everyday commands are just content moving between these trees:

```mermaid
flowchart LR
    W["Working tree<br/>(your editable files)"]
    I["Index / staging area<br/>(the proposed next commit)"]
    H["HEAD<br/>(last commit on this branch)"]
    W -->|"git add"| I
    I -->|"git commit"| H
    H -->|"git restore --staged"| I
    I -->|"git restore"| W
```

Why does the index exist at all? Other VCSs commit "whatever changed". Git inserts a deliberate composition step: you *craft* the next commit. Edited five files but only three belong together logically? Stage those three, commit, then stage the rest as a second commit. With `git add -p` you can even stage *individual hunks within one file*. The index is what makes small, focused, reviewable commits practical — and small focused commits are the difference between a useful history and a junk drawer.

> 💡 The index also holds a copy of *content*, not a list of filenames. `git add file.txt` stages the file *as it is right now*; edit it again afterwards and the new edit is unstaged until you `add` again. This surprises everyone once. `git status` will show the same file as both "staged" and "modified" — that's two different versions of it in two different trees.

### Reading `git status` through the model

```
Changes to be committed:            ← index differs from HEAD
        modified:   src/app.js
Changes not staged for commit:      ← working tree differs from index
        modified:   src/app.js
Untracked files:                    ← in working tree, in neither other tree
        notes.txt
```

Every line of `status` is a *difference between two trees*. So is every variant of `diff`, which is the same information as patches:

| Command | Compares | Question it answers |
|---------|----------|---------------------|
| `git diff` | working tree ↔ index | "What have I edited but not staged?" |
| `git diff --staged` | index ↔ HEAD | "What exactly will my next commit contain?" |
| `git diff HEAD` | working tree ↔ HEAD | "What's changed in total since the last commit?" |

`git diff --staged` before every commit is the cheapest code-review you will ever get. Make it a reflex.


[↑ Table of Contents](#table-of-contents)

## 3. Committing

```bash
git commit -m "Add login form validation"
```

A commit permanently records the **index** (not the working tree!) as a snapshot, wrapped in metadata. Conceptually, the commit object contains:

```mermaid
flowchart TB
    C["Commit<br/>author + date<br/>committer + date<br/>message<br/>parent: previous commit"]
    T["Tree<br/>(complete snapshot of<br/>every tracked file)"]
    P["Parent commit"]
    C -->|"points to"| T
    C -->|"points to"| P
```

Three facts that explain much of later Git:

1. **A commit points to a complete tree** — a full snapshot, as Module 01 promised, not a diff. Diffs you see in `git show` are *computed* on demand by comparing snapshots.
2. **A commit points to its parent(s).** History is a chain (later: a graph) of commits, each naming the one before it. "The history of a branch" is just: start at the tip, follow parents.
3. **A commit's ID is a hash of all of the above.** Same content + same metadata + same parent → same ID; change anything → different ID. This is why history can't be silently edited, and why "amending" a commit (Module 09) actually creates a *new* one.

### Commit messages that age well

A commit message has a structure, enforced by convention and rendered by every tool:

```
Short imperative summary, ≤ 50-ish chars

After a blank line, the body: explain WHY the change was needed,
what alternatives were rejected, what side effects to expect.
Wrap at ~72 chars. The diff already shows WHAT changed; the
message exists to record what the diff cannot show.
```

- Imperative mood ("Add validation", not "Added" / "Adds") — reads as *apply this commit to…*
- Subject alone for trivial changes (`-m`); editor-composed subject + body for anything a colleague (or you, in six months) might puzzle over.
- One logical change per commit. If the subject needs the word "and", consider two commits — the index makes that easy.

> 💡 `git commit -a -m "..."` stages every *tracked, modified* file and commits in one motion — convenient, but it bypasses the composition step and never picks up *new* files. Use deliberately, not habitually.


[↑ Table of Contents](#table-of-contents)

## 4. Ignoring files — `.gitignore`

Real projects generate noise: build output, dependency directories, editor swap files, `.env` secrets. The `.gitignore` file (committed to the repo like any other file, so the whole team shares it) lists patterns Git should never offer to track:

```gitignore
# comments start with #
node_modules/        # a trailing slash matches directories only
*.log                # glob: any .log file, any depth
/build               # leading slash anchors to repo root
!important.log       # ! re-includes something excluded above
docs/**/*.pdf        # ** crosses directory levels
```

Rules worth knowing before they bite:

- **Ignoring affects untracked files only.** A file already committed keeps being tracked no matter what `.gitignore` says. To untrack it while keeping it on disk: `git rm --cached <file>`, commit, *then* the ignore rule applies. (For secrets, that's not enough — the old commits still contain it; Module 16 covers real leak response.)
- Patterns are matched relative to the `.gitignore` file's location; you can place additional `.gitignore` files in subdirectories.
- Debug a surprising ignore with `git check-ignore -v <path>` — it names the file and line of the rule that matched.
- Personal, machine-local ignores (your editor's files) can go in `~/.config/git/ignore` instead of polluting every project's list.


[↑ Table of Contents](#table-of-contents)

## 5. Moving and removing tracked files

Deletion and renaming are *changes*, and Git wants them recorded like any other change:

```bash
git rm old-feature.js          # delete from working tree AND stage the deletion
git mv utils.js helpers.js     # rename and stage the rename
```

If you delete or rename with plain `rm`/`mv` instead, nothing is broken — Git just shows the difference as unstaged changes for you to `git add` (it detects a delete+add of identical content as a rename). `git mv` is mostly a convenience that does both filesystem and index in one step.

`git rm --cached <file>` is the special one: it removes the file *from the index only*, leaving your working copy on disk — the standard move for "oops, I committed something that should be ignored".


[↑ Table of Contents](#table-of-contents)

## 6. A complete first-session, annotated

```bash
git init                          # 1. create the repository (.git/)
git status                        # 2. on main, no commits, files untracked
git add README.md src/            # 3. stage: copy content into the index
git status                        # 4. "changes to be committed"
git diff --staged                 # 5. review exactly what will be recorded
git commit -m "Initial project skeleton"   # 6. index → permanent snapshot
git log --oneline                 # 7. there it is
echo "build/" >> .gitignore       # 8. declare noise
git add .gitignore && git commit -m "Ignore build output"
```

That ten-line loop — *edit, status, add, diff --staged, commit* — is 80 % of daily Git. Everything else in this course refines it.


[↑ Table of Contents](#table-of-contents)

## Summary

- `git init` creates `.git/` — the repository; your visible files are the working tree.
- **Three trees**: working tree (edit) → `git add` → index (compose the next commit) → `git commit` → HEAD (permanent snapshot). `git status` and the `diff` variants are tree-to-tree comparisons.
- A commit = complete tree snapshot + author/date/message + parent pointer, all sealed under a content hash.
- Messages: imperative subject ≤ 50, blank line, body that explains *why*. One logical change per commit.
- `.gitignore` keeps noise untracked (committed files need `git rm --cached` first); `git check-ignore -v` explains matches.
- `git rm` / `git mv` stage deletions and renames as ordinary changes.

**Next:** practice the whole loop in the [Module 02 lab](02-git-fundamentals-lab.md), then learn to interrogate history in Module 03.

[← Previous](01-why-version-control.md) · [Next module: Inspecting History →](03-inspecting-history.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
