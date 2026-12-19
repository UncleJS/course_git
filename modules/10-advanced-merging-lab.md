# Lab 10 — Advanced Merging & Cherry-picking

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](10-advanced-merging.md) · [Course home](../README.md) · [Next module →](11-debugging-with-git.md)

> **Goal:** run a maintenance-branch backport with cherry-pick (verified on both forges), disprove the `-X ours` myth experimentally, let `rerere` re-resolve a conflict for you, and walk the revert-a-merge trap with your eyes open.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — A product with a supported old release](#part-1--a-product-with-a-supported-old-release)
- [Part 2 — The backport (cherry-pick with provenance)](#part-2--the-backport-cherry-pick-with-provenance)
- [Part 3 — `-X ours` is not what people think](#part-3---x-ours-is-not-what-people-think)
- [Part 4 — `rerere`: resolve once, never again](#part-4--rerere-resolve-once-never-again)
- [Part 5 — Reverting a merge, and the trap](#part-5--reverting-a-merge-and-the-trap)
- [Part 6 — `range-diff` (mini-exercise)](#part-6--range-diff-mini-exercise)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–09 done.


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — A product with a supported old release

```bash
cd ~/git-course-labs
mkdir backport-lab && cd backport-lab && git init
printf 'def greet():\n    print("hello")\n' > app.py
git add . && git commit -m "App v1"
git tag -a v1.0.0 -m "1.0.0"
git branch release/1.x                  # maintenance branch stays here
printf 'def greet():\n    print("hello v2")\n\ndef farewell():\n    print("bye")\n' > app.py
git add . && git commit -m "v2 features: farewell"
echo "rate limiting" > limits.txt && git add . && git commit -m "Add rate limiting"
git lg
```


[↑ Back to TOC](#table-of-contents)

## Part 2 — The backport (cherry-pick with provenance)

1. A critical bug is found and fixed on `main`:

   ```bash
   sed -i 's/print("bye")/print("goodbye")  # SEC-101: sanitize/' app.py
   echo "input validation" > security.txt
   git add . && git commit -m "Fix SEC-101 input validation"
   ```

2. Customers on 1.x need it too. Backport:

   ```bash
   git switch release/1.x
   git cherry-pick -x main             # cherry-pick main's TIP commit (the fix)
   ```

   It conflicts on `app.py`: the fix edits the `farewell()` function, which 1.x doesn't have, so Git shows 1.x's `print("hello")` against main's whole v2 block (`hello v2` plus `farewell()` with the SEC-101 line) between the markers. `security.txt` has no conflict — it's already staged. The `app.py` hunk doesn't apply to 1.x, so keep 1.x's version of that file and continue with just `security.txt`:

   ```bash
   git status                           # UU app.py (conflicted), A security.txt (staged)
   git restore --ours app.py            # keep release/1.x's app.py, drop the markers
   git add app.py                       # mark resolved — never `git add` a file that still has markers
   git cherry-pick --continue
   git show --stat HEAD                 # only security.txt; note "(cherry picked from commit …)" — the -x trail
   git tag -a v1.0.1 -m "1.0.1: SEC-101 backport"
   ```

3. Create an **empty** `backport-lab` repository on both platforms first (GitHub: **New repository**, no README/license/.gitignore; Forgejo at `http://localhost:1920` as `coursemaster`: **+ → New Repository**, leave "Initialize repository" unticked). Then publish the whole topology to **both**:

   ```bash
   git remote add github  git@github.com:<your-username>/backport-lab.git
   git remote add forgejo forgejo-local:coursemaster/backport-lab.git
   git push github main release/1.x --follow-tags
   git push forgejo main release/1.x --follow-tags
   ```

4. **Track A (GitHub):** switch the branch selector to `release/1.x` → commits → open the backport — the `-x` line links the provenance. **Track B (Forgejo):** same inspection at `http://localhost:1920/coursemaster/backport-lab/commits/branch/release/1.x`. Note on both: same *change*, different *hash* than main's fix — siblings, not the same commit.


[↑ Back to TOC](#table-of-contents)

## Part 3 — `-X ours` is not what people think

Design an experiment that separates "conflicting hunks" from "their other changes".

1. ```bash
   git switch main
   git switch -c experiment/base
   printf 'alpha\nbravo\ncharlie\n' > exp.txt
   git add . && git commit -m "Baseline"
   git switch -c experiment/theirs
   sed -i 's/alpha/ALPHA-theirs/' exp.txt        # conflicting change (line 1)
   echo "delta-from-theirs" >> exp.txt           # NON-conflicting addition (line 4)
   git add . && git commit -m "Their changes"
   git switch experiment/base
   sed -i 's/alpha/ALPHA-ours/' exp.txt          # conflicting change (line 1)
   git add . && git commit -m "Our changes"
   ```

2. Predict, then merge with the tiebreaker:

   ```bash
   git merge -X ours experiment/theirs
   cat exp.txt
   ```

   ✅ Line 1 says `ALPHA-ours` (the conflict broke our way) **but `delta-from-theirs` is present** — their non-conflicting change merged in anyway. `-X ours` breaks ties; it does not exclude.

3. Now the strategy with the same name — note the radical difference:

   ```bash
   git switch -c experiment/sours experiment/base~1    # "Our changes", before the -X ours merge
   git merge -s ours experiment/theirs --no-edit
   cat exp.txt
   ```

   ✅ `ALPHA-ours`, `bravo`, `charlie` — and **no** `delta-from-theirs`. The merged tree contains **nothing** of theirs; only the merge commit's second parent records the absorption.


[↑ Back to TOC](#table-of-contents)

## Part 4 — `rerere`: resolve once, never again

1. Enable, then manufacture a recurring conflict:

   ```bash
   git config --global rerere.enabled true
   git switch main
   git switch -c feature/wording
   sed -i 's/hello v2/greetings, friend/' app.py
   git add . && git commit -m "Friendlier greeting"
   git switch main
   sed -i 's/hello v2/hello, world v2/' app.py
   git add . && git commit -m "Standardize greeting"
   ```

2. First encounter — resolve by hand, then **abort the merge anyway**:

   ```bash
   git merge feature/wording          # conflict; note "Recorded preimage" from rerere
   # resolve app.py to: print("greetings, world v2")
   git add app.py && git commit --no-edit     # "Recorded resolution" — rerere learned it
   git reset --hard HEAD~1            # undo the merge; we'll redo it "later"
   ```

3. Second encounter — watch the magic:

   ```bash
   git merge feature/wording
   cat app.py                          # ALREADY RESOLVED to your recorded answer
   git add app.py && git commit --no-edit
   git branch -d feature/wording
   ```

   The line `Resolved 'app.py' using previous resolution` is rerere earning its keep. Imagine rebase #7 of a long-lived branch.


[↑ Back to TOC](#table-of-contents)

## Part 5 — Reverting a merge, and the trap

1. Merge a small feature, then "discover" it must come out:

   ```bash
   git switch -c feature/banner
   echo "BANNER=on" > banner.cfg && git add . && git commit -m "Enable banner"
   git switch main && git merge --no-ff feature/banner --no-edit
   ls                                  # banner.cfg present
   git revert -m 1 HEAD --no-edit      # undo the merge; mainline = parent 1
   ls                                  # banner.cfg GONE
   ```

2. Weeks later, the feature is wanted after all. Walk into the trap deliberately:

   ```bash
   git merge feature/banner
   ```

   ✅ `Already up to date.` — **nothing happens.** The branch's commits are already ancestors of main; the revert didn't un-merge them, it just added an inverse. Now the way out:

   ```bash
   git log --oneline -5                       # find the revert commit
   git revert --no-edit <revert-commit>       # revert the revert
   ls                                          # banner.cfg restored
   git branch -d feature/banner
   ```

3. Push the final state everywhere: `git push github main && git push forgejo main`.


[↑ Back to TOC](#table-of-contents)

## Part 6 — `range-diff` (mini-exercise)

```bash
git switch -c series/v1 main
echo one > s.txt && git add . && git commit -m "Step 1"
echo two >> s.txt && git add . && git commit -m "Step 2"
git branch series/v2                       # save a copy of the series
git rebase -i main                         # reword "Step 1" to "Step 1 (clarified)"
git range-diff main series/v2 series/v1    # the report: commit 1 reworded, commit 2 unchanged
git switch main && git branch -D series/v1 series/v2
```

Read the output: `1: <hash> ! 1: <hash>` marks the changed commit — this is how reviewers audit a force-pushed PR rework.


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. After the backport, `main` and `release/1.x` each contain "the SEC-101 fix". Same commit?
2. State precisely what `-X ours` did to (a) the conflicting `alpha` line and (b) the non-conflicting `delta` line in Part 3.
3. What did rerere record in Part 4 step 2, and what triggered its replay in step 3?
4. Why did `git merge feature/banner` report "Already up to date" after the revert — and what made the feature come back?
5. When is `git merge -s ours <branch>` the right tool? Give the scenario in one sentence.

<details>
<summary>Answers</summary>

1. No — same change, different parents, therefore different hashes; the `-x` trailer documents their relationship.
2. (a) Resolved the conflict in our favor (ALPHA-ours won); (b) merged it in normally — `-X ours` affects only hunks that actually conflict.
3. It recorded the conflict's "preimage" (the conflicted state) and your resolution keyed to it; encountering an identical conflict hunk again, it auto-applied the stored resolution.
4. The feature branch's commits were already ancestors of `main` (revert adds an inverse commit; it removes nothing), so there was nothing to merge. Reverting the *revert* re-applied the changes.
5. When you want to declare a branch absorbed/superseded — record a merge so Git never offers its commits again — while taking none of its content.

</details>

[← Theory](10-advanced-merging.md) · [Next module: Debugging with Git →](11-debugging-with-git.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
