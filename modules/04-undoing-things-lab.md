# Lab 04 — Undoing Things

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](04-undoing-things.md) · [Course home](../README.md) · [Next module →](05-branching-merging.md)

> **Goal:** break a repository in every common way — and fix it every time. You'll discard edits, unstage, reset in all three modes, revert a *pushed* commit on both platforms, stash, and stage a full reflog rescue.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — A sandbox with history (both tracks)](#part-1--a-sandbox-with-history-both-tracks)
- [Part 2 — `restore`: the file-scoped undos](#part-2--restore-the-file-scoped-undos)
- [Part 3 — `reset`: all three modes](#part-3--reset-all-three-modes)
- [Part 4 — `stash`: the pause button](#part-4--stash-the-pause-button)
- [Part 5 — `revert`: undoing *published* history (both platforms)](#part-5--revert-undoing-published-history-both-platforms)
- [Part 6 — The reflog rescue (finale)](#part-6--the-reflog-rescue-finale)
- [Part 7 — `clean` (carefully)](#part-7--clean-carefully)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–03 done. You'll reuse `~/git-course-labs/no-vcs` (the `course-notes` repo with `github` and `forgejo` remotes) from Lab 02.


[↑ Table of Contents](#table-of-contents)

---

## Part 1 — A sandbox with history (both tracks)

```bash
cd ~/git-course-labs
mkdir undo-lab && cd undo-lab
git init
for i in 1 2 3 4 5; do
  echo "content $i" >> file.txt
  git add file.txt
  git commit -m "Commit $i"
done
git lg          # five commits; HEAD and main at commit 5
```


[↑ Table of Contents](#table-of-contents)

## Part 2 — `restore`: the file-scoped undos

1. Discard an unstaged edit (look, then leap):

   ```bash
   echo "terrible idea" >> file.txt
   git diff                      # LOOK at what you're about to discard
   git restore file.txt
   git status                    # clean — the edit is gone forever, by choice
   ```

2. Unstage without losing the edit:

   ```bash
   echo "good idea, wrong commit" >> file.txt
   git add file.txt
   git restore --staged file.txt
   git status                    # modified, unstaged — edit intact
   git restore file.txt          # now discard it for the next exercise
   ```

3. Resurrect an old version of a file:

   ```bash
   git restore --source HEAD~3 file.txt
   cat file.txt                  # the 2-line version from Commit 2
   git restore file.txt          # back to HEAD's version
   ```


[↑ Table of Contents](#table-of-contents)

## Part 3 — `reset`: all three modes

Predict `git status` + `git lg` **before** each command.

1. **Soft** — recombine the last two commits into one:

   ```bash
   git reset --soft HEAD~2
   git status                    # changes staged; branch at Commit 3
   git commit -m "Commits 4+5 combined"
   git lg
   ```

2. **Mixed** (default) — dissolve a commit into unstaged work:

   ```bash
   git reset HEAD~1
   git status                    # changes present, NOT staged
   git add file.txt && git commit -m "Recommitted after mixed reset"
   ```

3. **Hard** — discard a commit outright (we'll rescue it in Part 6):

   ```bash
   git lg                        # note the current tip's hash!
   git reset --hard HEAD~1
   git lg                        # tip gone from view
   cat file.txt                  # content rolled back too
   ```

4. Feel the real danger of `--hard` — uncommitted work:

   ```bash
   echo "precious uncommitted thought" >> file.txt
   git reset --hard HEAD
   grep precious file.txt || echo "GONE — and no command brings it back"
   ```

   ⚠️ That is the lesson of the module. Committed work: recoverable. Uncommitted work + `--hard`: gone.


[↑ Table of Contents](#table-of-contents)

## Part 4 — `stash`: the pause button

1. Start work, get "interrupted", stash:

   ```bash
   echo "half-finished feature" >> file.txt
   git stash push -m "WIP: feature halfway"
   git status                    # clean tree for the urgent task
   ```

2. Do the urgent fix and commit it:

   ```bash
   echo "urgent hotfix" >> hotfix.txt
   git add hotfix.txt && git commit -m "Urgent hotfix"
   ```

3. Resume:

   ```bash
   git stash list
   git stash show -p stash@{0}
   git stash pop
   git status                    # WIP back, stash stack empty
   git restore file.txt          # tidy up for the next part
   ```


[↑ Table of Contents](#table-of-contents)

## Part 5 — `revert`: undoing *published* history (both platforms)

1. Wire the sandbox to both forges. Create an empty repo `undo-lab` on GitHub and on Forgejo (no initialization), then:

   ```bash
   git remote add github git@github.com:<your-username>/undo-lab.git
   git remote add forgejo forgejo-local:coursemaster/undo-lab.git
   git push -u github main
   git push -u forgejo main
   ```

2. Push a "bad" commit to both:

   ```bash
   echo "BROKEN CODE" >> file.txt
   git add file.txt && git commit -m "Deploy broken feature"
   git push github main && git push forgejo main
   ```

3. It's published — teammates may have fetched it. **Reset is now off the table.** Revert:

   ```bash
   git revert --no-edit HEAD
   git lg                        # bad commit AND its inverse, both in history
   git push github main && git push forgejo main
   ```

4. **Track A:** on GitHub, open the commit list — both commits visible, and the repo's files show no `BROKEN CODE`. Open the revert commit: GitHub renders the inverse diff.
5. **Track B:** same checks on http://localhost:1920/coursemaster/undo-lab — and notice Forgejo's commit page offers a **Revert** button on commits, creating the inverse via the web UI. Forges expose the same primitive.


[↑ Table of Contents](#table-of-contents)

## Part 6 — The reflog rescue (finale)

Stage a disaster and walk out of it.

1. Make valuable work, then "lose" it:

   ```bash
   echo "the best idea of my career" >> file.txt
   git add file.txt && git commit -m "Career-best idea"
   git lg                        # note the hash if you like — or don't, reflog has it
   git reset --hard HEAD~1       # disaster: the commit vanishes from the branch
   git lg                        # no trace
   ```

2. Breathe. Read the journal:

   ```bash
   git reflog | head -5
   ```

   The top entries show the reset and, just below it, the commit `Career-best idea` with its hash.

3. Rescue — park a branch on it first (the calm way), verify, then restore `main`:

   ```bash
   git branch rescued <hash-from-reflog>
   git show rescued --stat            # confirm it's the right commit
   git reset --hard rescued           # main points at the rescued commit again
   git branch -d rescued
   git lg                             # all is as it was
   ```

✅ You have now personally survived the scariest-looking Git situation there is. It took three commands.


[↑ Table of Contents](#table-of-contents)

## Part 7 — `clean` (carefully)

```bash
touch scratch1.tmp scratch2.tmp && mkdir junk && touch junk/x
git clean -nd        # DRY RUN — read the list
git clean -fd        # delete them
```

⚠️ Never run `clean -f` without `-n` first; never add `-x` casually (it deletes ignored files — including `.env`).


[↑ Table of Contents](#table-of-contents)

---

## Check your understanding

1. `restore --staged` vs `reset --soft HEAD~1` — both "unstage" in some sense. What's the actual difference?
2. Your last three commits are unpushed and embarrassing; you want their *changes* back as one tidy commit. Exact command sequence?
3. Why was revert the only correct choice in Part 5, and what would have happened had you used `reset --hard` + pushed?
4. In Part 6, where did the "lost" commit live between the `reset --hard` and the rescue?
5. Which two commands in this lab permanently destroyed data, and what did they have in common?

<details>
<summary>Answers</summary>

1. `restore --staged <file>` copies HEAD's version into the index for a file — no commits change. `reset --soft HEAD~1` moves the *branch* back one commit, leaving that commit's changes staged.
2. `git reset --soft HEAD~3` then `git commit -m "..."` (`--mixed` also works, with re-staging).
3. The bad commit was on both remotes; others could have fetched it. A reset+force-push would rewrite shared history and orphan their work; revert moves history forward instead.
4. In the object database, referenced only by the reflog — unreachable from any branch but fully intact.
5. `git restore file.txt` over unstaged edits, `git reset --hard` over uncommitted edits (and `git clean -fd`). Common thread: they destroyed work that had **never been committed** — Git can only protect what it has recorded.

</details>

[← Theory](04-undoing-things.md) · [Next module: Branching & Merging →](05-branching-merging.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
