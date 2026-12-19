# Lab 17 — Git Internals + Capstone

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](17-git-internals-capstone.md) · [Course home](../README.md)

> **Goal:** Act I — build a commit from raw plumbing and read every part of `.git/` with your own eyes. Act II — the capstone: a project taken from nothing to a signed, reviewed, CI-gated, released v1.0.0 on both platforms, from memory.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Act I — Internals safari](#act-i--internals-safari)
  - [Part 1 — Objects, hand-made](#part-1--objects-hand-made)
  - [Part 2 — Refs, HEAD, reflog: just files](#part-2--refs-head-reflog-just-files)
  - [Part 3 — Packfiles: where deltas finally live](#part-3--packfiles-where-deltas-finally-live)
  - [Part 4 — Worktrees & attributes (quick hands-on)](#part-4--worktrees--attributes-quick-hands-on)
- [Act II — The capstone](#act-ii--the-capstone)
  - [Phase 1 — Foundation *(Modules 02, 04, 12)*](#phase-1--foundation-modules-02-04-12)
  - [Phase 2 — Two platforms, protected *(Modules 06, 07)*](#phase-2--two-platforms-protected-modules-06-07)
  - [Phase 3 — Quality gates *(Modules 11, 13)*](#phase-3--quality-gates-modules-11-13)
  - [Phase 4 — Provenance & release *(Modules 08, 16, 13)*](#phase-4--provenance--release-modules-08-16-13)
  - [Phase 5 — Stress test *(Modules 09, 10, 15)*](#phase-5--stress-test-modules-09-10-15)
  - [Phase 6 — Prove the model *(Modules 01, 17)*](#phase-6--prove-the-model-modules-01-17)
  - [Done?](#done)
- [Check your understanding (the last one)](#check-your-understanding-the-last-one)

## Prerequisites

- The whole course. Especially Labs 05 (refs), 11 (fsck), 15 (packs), 16 (signing).


[↑ Back to TOC](#table-of-contents)

---

## Act I — Internals safari

### Part 1 — Objects, hand-made

1. An empty repository — count the objects (none):

   ```bash
   cd ~/git-course-labs
   mkdir plumbing-lab && cd plumbing-lab && git init
   find .git/objects -type f | wc -l        # 0
   ```

2. Write a **blob** directly — no working-tree file involved at all:

   ```bash
   BLOB=$(echo "hello, internals" | git hash-object -w --stdin)
   echo $BLOB                                # its content-address
   find .git/objects -type f                 # objects/<2 chars>/<38 chars> — there it is
   git cat-file -t $BLOB                     # blob
   git cat-file -p $BLOB                     # hello, internals
   ```

3. Prove content-addressing: hash the same content again —

   ```bash
   echo "hello, internals" | git hash-object -w --stdin    # SAME oid. Stored once, forever.
   ```

4. Put the blob into the **index** under a filename (the tree will own the name, remember):

   ```bash
   git update-index --add --cacheinfo 100644,$BLOB,greeting.txt
   git ls-files -s                           # the index: mode, oid, stage, path
   git status                                # fun: staged file that doesn't exist on disk!
   ```

5. Serialize the index as a **tree**, wrap it in a **commit**, and crown it with a **ref**:

   ```bash
   TREE=$(git write-tree)
   git cat-file -p $TREE                     # 100644 blob <BLOB>  greeting.txt
   COMMIT=$(git commit-tree $TREE -m "Built from raw plumbing")
   git cat-file -p $COMMIT                   # tree, author, committer, message — no parent (first commit)
   git update-ref refs/heads/main $COMMIT
   git log --oneline                         # porcelain agrees: one commit
   git restore .                             # materialize the working tree from the index
   cat greeting.txt
   ```

   ✅ You just performed `git add` + `git commit` with five primitives. There is no deeper layer — this *is* Git.

6. One more commit the normal way, then walk the graph by hand:

   ```bash
   echo "second file" > notes.txt && git add . && git commit -m "Add notes"
   git cat-file -p HEAD                          # note the parent line
   git cat-file -p HEAD^{tree}                   # TWO entries; greeting.txt's blob oid UNCHANGED (shared!)
   git cat-file -p HEAD~1^{tree}                 # old tree: one entry
   ```



### Part 2 — Refs, HEAD, reflog: just files

```bash
cat .git/HEAD                          # ref: refs/heads/main
cat .git/refs/heads/main               # the commit oid
git update-ref refs/heads/main HEAD~1  # move the branch with plumbing…
git log --oneline                      # …history "lost" (it isn't — you know better by now)
cat .git/logs/refs/heads/main          # the reflog: a plain text journal — read your own rescue map
git update-ref refs/heads/main main@{1} # move it back to where the reflog says it was one step ago
git log --oneline                      # restored (Module 04, now with X-ray vision)
```



### Part 3 — Packfiles: where deltas finally live

```bash
for i in $(seq 1 50); do echo "line $i" >> big.txt; git add big.txt; git commit -qm "grow $i"; done
find .git/objects -type f | wc -l       # ~150 loose objects
git gc --quiet
find .git/objects -type f               # collapsed: one .pack + .idx (+ .rev), plus info/packs and info/commit-graph
ls .git/objects/pack/
git verify-pack -v .git/objects/pack/*.idx | head -15
git verify-pack -v .git/objects/pack/*.idx | grep chain | head -3
```

Read the `verify-pack` output. Every line has five columns: oid, type, size, size in the pack, offset. A **deltified** object has two more: its delta-chain depth and the oid of the base object it is stored against. So 50 near-identical versions of `big.txt` become one whole copy plus tiny diffs. Check which version is whole: `git rev-parse HEAD:big.txt` is a line *without* the extra columns. Git keeps the **newest** version whole and stores older ones as deltas, because recent versions are the ones you read most. Module 01's "snapshots conceptually, deltas in storage", verified empirically.



### Part 4 — Worktrees & attributes (quick hands-on)

```bash
git worktree add ../plumbing-hotfix main~5     # a second checkout, 5 commits back
git worktree list
ls ../plumbing-hotfix                          # independent working tree, same object DB
cat ../plumbing-hotfix/.git                    # a FILE pointing home — the mechanism
git worktree remove ../plumbing-hotfix

printf '*.txt text eol=lf\n*.bin binary\n' > .gitattributes
git add . && git commit -m "Add attributes rulebook"
git check-attr -a big.txt                      # which rules apply to a path
```


[↑ Back to TOC](#table-of-contents)

---

## Act II — The capstone

Build **`taskcli`** — a tiny task-list shell tool — from `git init` to a signed, reviewed, CI-verified `v1.0.0` released on **both** platforms. This is a *checklist*; the commands live in your fingers (and the [CHEATSHEET](../CHEATSHEET.md) if they don't yet). Tick every box.

### Phase 1 — Foundation *(Modules 02, 04, 12)*

- [ ] New repo `taskcli` locally; sensible `.gitignore` from day one.
- [ ] `task.sh`: `add <text>` appends to `tasks.txt`; `list` prints numbered tasks. Small, *focused* commits with conventional messages (`feat:`, `docs:`…).
- [ ] A `commit-msg` hook enforcing Conventional Commits, in a committed `githooks/` dir wired via `core.hooksPath`.
- [ ] Deliberately break something, then fix it using **reset** (unpushed). Recover something via **reflog**.

### Phase 2 — Two platforms, protected *(Modules 06, 07)*

- [ ] Empty repos on GitHub and Forgejo; remotes `github` + `forgejo`; push `main` to both.
- [ ] Protect `main` on both: PRs only, 1 approval (Forgejo: review from `devtwo`), no force-push.
- [ ] Feature branch `feat/done-command` (`done <n>` marks a task), via a **PR on Forgejo** with `devtwo` as a real reviewer requesting one change. Merge it with a **merge commit**.
- [ ] Feature branch `feat/clear-command` (`clear` empties the list), via a **PR on GitHub** (solo-review flow). **Squash-merge** it. Compare the two shapes in `git log --graph`.
- [ ] Keep **one** `main`. Merge each PR on one forge only, then sync: `git pull <that-forge> main` locally and push the same `main` to the other forge. Never merge different PRs on each side independently, or the two `main`s diverge and can't both be pushed to. The sync push bypasses the PR-only rule, so allow it for yourself only: on GitHub, leave *Do not allow bypassing the above settings* unchecked (repo admins can push); on Forgejo, add your user to the rule's push allowlist. Use the same habit for every later merge in this capstone.

### Phase 3 — Quality gates *(Modules 11, 13)*

- [ ] `test.sh` covering add/list/done. Find-a-bug drill: plant a bug 10+ commits deep on a branch, convict it with `git bisect run`, fix forward.
- [ ] CI workflow on **both** platforms (`.github/workflows/` + `.forgejo/workflows/`, your runner from Lab 13) running `test.sh` on push + PR.
- [ ] Make the CI check **required** on both `main`s. Prove it: open a PR with a failing test → blocked → fix → green → merge (on one forge, then sync the other).

### Phase 4 — Provenance & release *(Modules 08, 16, 13)*

- [ ] SSH signing on (`commit.gpgsign true`); keys registered/verified on both forges, and your committer email verified on both accounts (Module 16 §3); commits show **Verified** on both.
- [ ] Tag **signed** `v1.0.0`; push with tags; tag-triggered release workflow publishes a release with a tar.gz + SHA256SUMS on at least one platform (both for full marks).
- [ ] `git describe --tags` returns `v1.0.0` exactly. Run `git verify-tag v1.0.0` and `git verify-commit HEAD`.

### Phase 5 — Stress test *(Modules 09, 10, 15)*

- [ ] Maintenance branch `release/1.x` at `v1.0.0`; continue work on `main` (`feat:` something for 1.1); **cherry-pick -x** a fix from `main` to `release/1.x`; tag `v1.0.1` there.
- [ ] On a feature branch: three messy commits → `rebase -i` into one clean commit → `push --force-with-lease` to the *branch* (verify the protected `main` would refuse the same).
- [ ] Commit a 2 MB binary "asset" on a branch, realize the mistake, migrate it to **LFS** properly, and confirm history holds only a pointer.

### Phase 6 — Prove the model *(Modules 01, 17)*

- [ ] In your final repo: use `cat-file -p` to walk HEAD → tree → one blob, and screenshot/note the chain.
- [ ] `git verify-pack` after a `gc`: find one delta chain.
- [ ] The distributed finale: migrate the whole project from Forgejo to a brand-new empty GitHub repo (`taskcli-migrated`), and confirm everything survived, tags and LFS content included. Git's mirror copies refs and objects, but **not** LFS content, which lives in the forge's separate LFS store (Phase 5 put an asset there). So move both:

  ```bash
  cd ~/git-course-labs
  git clone --mirror forgejo-local:coursemaster/taskcli.git taskcli-mirror.git
  cd taskcli-mirror.git
  git lfs fetch --all                 # download every LFS object any ref points to
  git lfs push --all git@github.com:<your-username>/taskcli-migrated.git   # upload them first
  git push --mirror git@github.com:<your-username>/taskcli-migrated.git    # then every ref
  ```

  Forgejo keeps a `refs/pull/<n>/head` ref for each PR, and the mirror copies them. GitHub refuses pushes to `refs/pull/*`, so expect `[remote rejected] … (deny updating a hidden ref)` lines for those; your branches and tags still arrive.

  Then clone `taskcli-migrated` fresh and check: `git log --oneline --all`, `git tag`, `git lfs ls-files` on the asset branch, and that the asset is real content, not a pointer. **That** is what you now know in your bones: *the repository is yours; platforms are interchangeable lenses.*

### Done?

Compare the experience with Lab 01's copy-and-rename mess. Then go look at any real project's history with `git lg`, `blame -w -C`, `log -L`, `cat-file -p` — none of it is mysterious anymore.


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding (the last one)

1. Why does Git store filenames in trees rather than blobs, and name one user-visible behavior that follows from it.
2. Reconstruct from memory: the five plumbing steps that equal `add` + `commit`.
3. Two commits in a row each contain a 10 MB file that didn't change. How much space do the two snapshots' copies of it consume, and which mechanism is responsible?
4. Your colleague says "Git stores diffs". Give the precise two-level answer.
5. After the whole course: what, in one sentence each, do Git, a forge, and CI *respectively* provide?

<details>
<summary>Answers</summary>

1. Blobs are pure content-addressed data; the same content under different names (or the same name in different directories) reuses one blob. Consequence: renames aren't recorded — Git *detects* them heuristically (`--follow`, `-C`) by content similarity.
2. `hash-object -w` (blob) → `update-index --add --cacheinfo` (stage it) → `write-tree` (tree from index) → `commit-tree -p <parent> -m` (commit) → `update-ref refs/heads/<branch>` (move the branch).
3. ~10 MB once: both trees reference the identical blob (same content → same hash → one object). Content addressing.
4. Conceptually false — every commit references a complete tree (a full snapshot). At the *storage* layer only, packfiles delta-compress similar objects as an invisible optimization.
5. Git: a distributed, content-addressed, tamper-evident history database with branching/merging. A forge: hosting plus the collaboration layer (PRs, reviews, protections, releases, identity) around Git data. CI: machines that verify every change and gate integration on the verdict.

</details>

[← Theory](17-git-internals-capstone.md) · [Course home](../README.md) — **Congratulations. Course complete.** 🎓

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
