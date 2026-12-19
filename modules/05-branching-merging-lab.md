# Lab 05 — Branching & Merging

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](05-branching-merging.md) · [Course home](../README.md) · [Next module →](06-remotes-synchronization.md)

> **Goal:** see that a branch is a pointer file with your own eyes, perform both merge types, resolve a two-file conflict end-to-end, survive detached HEAD, and read the resulting graph on both platforms.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — A branch is a file](#part-1--a-branch-is-a-file)
- [Part 2 — Fast-forward merge](#part-2--fast-forward-merge)
- [Part 3 — Three-way merge (no conflict)](#part-3--three-way-merge-no-conflict)
- [Part 4 — Conflict! (and calm resolution)](#part-4--conflict-and-calm-resolution)
- [Part 5 — Detached HEAD without fear](#part-5--detached-head-without-fear)
- [Part 6 — The graph on both platforms](#part-6--the-graph-on-both-platforms)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–04 done. The `git lg` alias from Lab 03.


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — A branch is a file

```bash
cd ~/git-course-labs
mkdir branch-lab && cd branch-lab && git init
echo "# Recipes" > README.md
git add . && git commit -m "Initial commit"
echo "flour, water, salt" > bread.txt
git add . && git commit -m "Add bread recipe"
```

1. Look at the pointer machinery directly:

   ```bash
   cat .git/HEAD                    # ref: refs/heads/main
   cat .git/refs/heads/main         # a commit hash
   git rev-parse main               # same hash — the robust way to read a branch
   git rev-parse HEAD               # same hash again
   ```

2. Create a branch and observe — *no files copied, one pointer written*:

   ```bash
   git branch feature/pizza
   cat .git/refs/heads/feature/pizza   # identical hash to main
   git rev-parse feature/pizza main    # the same comparison, asked of Git
   git branch -vv
   ```

   💡 In a fresh repo each branch is a small file under `.git/refs/heads/`. Git may later move refs into `.git/packed-refs` (after `git gc`), and repos using the newer *reftable* format have no such files at all — so in scripts and everyday use, read refs with `git rev-parse <branch>`, not `cat`.

3. Switch, and watch `HEAD` change (and nothing else):

   ```bash
   git switch feature/pizza
   cat .git/HEAD                    # ref: refs/heads/feature/pizza
   ```


[↑ Back to TOC](#table-of-contents)

## Part 2 — Fast-forward merge

1. Commit twice on the feature branch:

   ```bash
   echo "dough: flour, water, yeast" > pizza.txt
   git add . && git commit -m "Add pizza dough"
   echo "topping: tomato, mozzarella" >> pizza.txt
   git add . && git commit -m "Add pizza topping"
   git lg                           # feature 2 ahead; main behind on the same line
   ```

2. Merge into `main` — predict what happens first:

   ```bash
   git switch main
   git merge feature/pizza
   git lg
   ```

   ✅ Output says `Fast-forward` — `main` simply slid forward; no merge commit; straight-line history. Why? `main` had no commits of its own since the branch point.

3. Clean up the merged branch:

   ```bash
   git branch --merged              # feature/pizza is contained in main
   git branch -d feature/pizza
   ```


[↑ Back to TOC](#table-of-contents)

## Part 3 — Three-way merge (no conflict)

1. Diverge on purpose — different files on each branch:

   ```bash
   git switch -c feature/salad
   echo "lettuce, tomato, olives" > salad.txt
   git add . && git commit -m "Add salad recipe"
   git switch main
   echo "Recipes for the whole family" >> README.md
   git add . && git commit -m "Expand README"
   git lg                           # two diverged lines — a real fork in the graph
   ```

2. Merge — Git needs a real merge commit now:

   ```bash
   git merge feature/salad          # editor opens with the default message; save
   git lg                           # the two lines join in a commit with TWO parents
   git show HEAD                    # note the "Merge:" line listing both parents
   git rev-parse HEAD^1 HEAD^2      # Module 03's ^N — both parents by name
   git branch -d feature/salad
   ```


[↑ Back to TOC](#table-of-contents)

## Part 4 — Conflict! (and calm resolution)

1. Make both branches edit **the same line**:

   ```bash
   git switch -c feature/metric
   sed -i 's/flour, water, salt/500g flour, 350ml water, 10g salt/' bread.txt
   git add . && git commit -m "Use metric measurements"
   git switch main
   sed -i 's/flour, water, salt/3 cups flour, 1.5 cups water, 2 tsp salt/' bread.txt
   git add . && git commit -m "Use cup measurements"
   ```

2. Collide:

   ```bash
   git merge feature/metric
   git status                       # "Unmerged paths: bread.txt"
   cat bread.txt                    # the <<<<<<< ======= >>>>>>> markers
   ```

3. First, practice the escape hatch — abort and confirm everything is restored:

   ```bash
   git merge --abort
   git status && cat bread.txt      # pristine pre-merge state
   ```

4. Merge again, and this time resolve. Edit `bread.txt` to a *combination* (the human answer no algorithm could produce), removing **all** marker lines:

   ```bash
   git merge feature/metric
   # edit bread.txt to exactly:
   #   500g (3 cups) flour, 350ml (1.5 cups) water, 10g (2 tsp) salt
   git add bread.txt                # declare it resolved
   git status                       # "All conflicts fixed but you are still merging"
   ```

5. ⚠️ Before committing, verify no markers survived — a classic real-world bug. Check what you are *about to commit* (the index):

   ```bash
   git diff --cached --check        # silence = clean; "leftover conflict marker" = go back and fix
   grep -n '<<<<<<<' -r . --exclude-dir=.git || echo "no leftover markers"
   ```

   Plain `git diff --check` would not help here: it compares the working tree with the index, and after `git add` those are identical.

6. Commit the merge and tidy up:

   ```bash
   git commit                       # accept the default merge message
   git diff --check HEAD^1 HEAD     # after the fact: what the merge brought into main
   git lg
   git branch -d feature/metric
   ```

   💡 Why not `git show --check HEAD`? For a merge commit `git show` prints a *combined* diff, and `--check` reports nothing for it. Diffing against the first parent (or `git show --check --first-parent HEAD`) does catch committed markers.


[↑ Back to TOC](#table-of-contents)

## Part 5 — Detached HEAD without fear

```bash
git switch --detach HEAD~3
git lg | head -8                  # HEAD floats free of any branch
echo "experiment" > exp.txt && git add . && git commit -m "Experiment off-branch"
git switch -c experiment-kept     # rescue the commit onto a real branch
git lg
git switch main && git branch -D experiment-kept
```

The rule you just practiced: *detached commits are fine — give them a branch before you leave.*


[↑ Back to TOC](#table-of-contents)

## Part 6 — The graph on both platforms

1. Create `branch-lab` (empty) on each platform and push `main`. Its history contains every merge you made — the feature branches themselves were deleted, so `main` is all there is to push:

   ```bash
   git remote add github git@github.com:<your-username>/branch-lab.git
   git remote add forgejo forgejo-local:coursemaster/branch-lab.git
   git push -u github main
   git push -u forgejo main
   ```

2. **Track A (GitHub):** repo → Commits. Spot the merge commits ("Merge branch …"). Note GitHub's default commit list is *linear*. The graph shows in **Insights → Network**, but GitHub offers the network graph only for **public** repositories (or with a paid plan). If your `branch-lab` is private, either make it public for this step (Settings → Danger Zone → Change visibility) or skip it — Track B shows the same graph.
3. **Track B (Forgejo):** repo → Commits, and then the **Graph** view (`http://localhost:1920/coursemaster/branch-lab/graph`) — Forgejo draws the full commit graph natively, exactly like `git lg`. Find your three-way merge and your conflict-resolution merge; click each and inspect both parents.


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. Why is creating a branch in Git O(1) regardless of repository size?
2. What condition made Part 2's merge a fast-forward, and what flag would have produced a merge commit anyway?
3. In the merge commit from Part 3, what are `HEAD^1` and `HEAD^2` respectively?
4. During Part 4's conflict, what did `git add bread.txt` actually communicate to Git?
5. You committed in detached HEAD and switched away without creating a branch. Is the commit lost? How would you get it back?

<details>
<summary>Answers</summary>

1. Because a branch is just a 41-byte file containing a commit hash — nothing about the working tree or history is copied.
2. `main`'s tip was an ancestor of `feature/pizza`'s tip (no commits unique to `main`); `git merge --no-ff` would force a merge commit regardless.
3. `^1` = the tip of the branch you were on (`main`'s pre-merge commit); `^2` = the tip of the merged branch (`feature/salad`).
4. "This file's conflict is resolved; the version now in the index is the merged result."
5. Not lost — it's in the object database, findable via `git reflog`, then `git branch <name> <hash>` to anchor it.

</details>

[← Theory](05-branching-merging.md) · [Next module: Remotes & Synchronization →](06-remotes-synchronization.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
