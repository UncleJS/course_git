# Lab 02 — Git Fundamentals

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](02-git-fundamentals.md) · [Course home](../README.md) · [Next module →](03-inspecting-history.md)

> **Goal:** internalize the three-trees loop — edit → status → add → diff --staged → commit — on a real repo, publish it to both platforms, and rescue a "secret" committed by mistake.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — From chaos to repository (both tracks)](#part-1--from-chaos-to-repository-both-tracks)
- [Part 2 — The three trees, felt in the hands](#part-2--the-three-trees-felt-in-the-hands)
- [Part 3 — .gitignore and the accidental secret](#part-3--gitignore-and-the-accidental-secret)
- [Part 4 — Publish to both platforms](#part-4--publish-to-both-platforms)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–01 done. Forgejo running (`./scripts/start.sh` if not).


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — From chaos to repository (both tracks)

Convert Lab 01's copy-and-rename mess into a proper repo.

1. ```bash
   cd ~/git-course-labs/no-vcs
   git init
   git status
   ```
   Note: branch `main`, "No commits yet", four untracked files.

2. Keep the real file, record the others' demise honorably:

   ```bash
   mv notes-final-REALLY.txt notes.txt    # overwrite: the latest copy wins
   rm notes-v2.txt notes-v2-final.txt
   git add notes.txt
   git status
   ```

3. Make the first commit and admire it:

   ```bash
   git commit -m "Start tracking project notes"
   git log --oneline
   ```


[↑ Back to TOC](#table-of-contents)

## Part 2 — The three trees, felt in the hands

This sequence is the heart of the lab. Predict each `status` output **before** running it.

1. Edit and stage:

   ```bash
   echo "Agenda for Monday" >> notes.txt
   git status                  # modified, NOT staged
   git add notes.txt
   git status                  # staged
   ```

2. Now edit **again**, after staging:

   ```bash
   echo "Agenda for Tuesday" >> notes.txt
   git status
   ```

   ✅ The same file appears under **both** "Changes to be committed" *and* "Changes not staged" — the index holds the Monday version, the working tree holds Monday+Tuesday. Prove it:

   ```bash
   git diff               # working tree vs index → shows only the Tuesday line
   git diff --staged      # index vs HEAD        → shows only the Monday line
   ```

3. Commit and observe what got recorded:

   ```bash
   git commit -m "Add Monday agenda"
   git show --stat HEAD
   git status             # Tuesday line still unstaged — commits record the INDEX
   git add notes.txt && git commit -m "Add Tuesday agenda"
   ```

4. Partial staging — the index's superpower. Create mixed changes and stage only one hunk:

   ```bash
   printf 'line one\nline two\nline three\nline four\nline five\n' > story.txt
   git add story.txt && git commit -m "Add story"
   sed -i '1s/one/ONE/' story.txt
   sed -i '5s/five/FIVE/' story.txt
   git add -p story.txt
   ```

   When prompted, answer `s` to split if offered, then `y` for the first hunk and `n` for the second. Verify the split:

   ```bash
   git diff --staged   # only the ONE change
   git diff            # only the FIVE change
   git commit -m "Capitalize opening line"
   git add story.txt && git commit -m "Capitalize closing line"
   ```


[↑ Back to TOC](#table-of-contents)

## Part 3 — .gitignore and the accidental secret

1. Create noise and a "secret", and watch Git offer to track them:

   ```bash
   mkdir build && echo "artifact" > build/out.bin
   echo "API_KEY=supersecret123" > .env
   git status     # both untracked — danger
   ```

2. Commit the secret *on purpose* (to practice the rescue):

   ```bash
   git add .env && git commit -m "Add environment config"   # oops!
   ```

3. Write the ignore rules first, and watch them *not* help with `.env`:

   ```bash
   printf '.env\nbuild/\n' > .gitignore
   echo "API_KEY=rotated456" > .env
   git status --short              # ' M .env' — still tracked, the rule is ignored for it
   git ls-files                    # .env is still in the index
   git check-ignore -v .env build/out.bin   # only build/out.bin is reported: tracked files are exempt
   ```

   `build/` vanished from `git status` at once (it was untracked), but `.env` still shows as modified: an ignore rule never applies to a file that is already tracked.

4. Rescue: untrack `.env` (keeping your local copy) and commit together with the ignore rules:

   ```bash
   git rm --cached .env
   git add .gitignore
   git commit -m "Stop tracking .env; ignore secrets and build output"
   git status                      # clean — .env still on disk, now invisible
   git check-ignore -v .env build/out.bin   # now both are reported
   ```

   ⚠️ Understand what you did and did not fix: the *current* state no longer tracks `.env`, but the secret **still exists in the earlier commit** (`git show HEAD~1:.env` proves it). On a private practice repo that's fine; for a real leak the key must be rotated and history rewritten — Module 16 covers the full protocol. Remember this moment.

5. Practice rename/remove as recorded changes:

   ```bash
   git mv story.txt chapter1.txt
   git status
   git commit -m "Rename story to chapter1"
   ```


[↑ Back to TOC](#table-of-contents)

## Part 4 — Publish to both platforms

1. **Track A (GitHub):** create an empty repo `course-notes` (no README/license), then:

   ```bash
   git remote add github git@github.com:<your-username>/course-notes.git
   git push -u github main
   ```

   Browse the repo on GitHub: open the commit list and click your `git add -p` pair — two clean, single-purpose commits instead of one blob. *That's* why the index exists.

2. **Track B (Forgejo):** create an empty repo `course-notes` on http://localhost:1920 (**＋ → New Repository**, don't initialize), then:

   ```bash
   git remote add forgejo forgejo-local:coursemaster/course-notes.git
   git push -u forgejo main
   ```

   Browse the same commits on your forge. Check the commit IDs against GitHub's — **identical hashes**, because a commit's ID is a pure function of its content, metadata, and parents. No platform involved.

3. Check what you actually published: on both platforms, view the file list at the latest commit — `.gitignore` is there, `.env` is not. Now open the "Add environment config" commit: `.env` **is** there, secret and all. Pushing a branch pushes its whole history, so the secret *was* pushed to both platforms. Lesson locked in.


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. A file shows up under both "Changes to be committed" and "Changes not staged for commit". What happened?
2. What exactly does `git commit` snapshot — the working tree or the index? Cite something from Part 2 as evidence.
3. In Part 3 step 3, after adding `.env` to `.gitignore`, why did `git status` still show it as modified until `git rm --cached`?
4. Why were the commit hashes identical on GitHub and Forgejo?
5. When would you reach for `git add -p`?

<details>
<summary>Answers</summary>

1. The file was edited, staged, then edited again — the index and working tree hold different versions.
2. The index: after committing in Part 2 step 3, the Tuesday edit (made after staging) was still present as an unstaged change.
3. `.gitignore` only prevents *untracked* files from being tracked; already-tracked files must be removed from the index first.
4. A commit ID hashes the snapshot, metadata, and parent chain — none of which depends on the hosting platform; both remotes received the same objects.
5. When one file contains multiple unrelated changes and you want to commit them separately as focused, reviewable commits.

</details>

[← Theory](02-git-fundamentals.md) · [Next module: Inspecting History →](03-inspecting-history.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
