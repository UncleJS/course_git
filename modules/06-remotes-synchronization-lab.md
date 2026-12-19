# Lab 06 — Remotes & Synchronization

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](06-remotes-synchronization.md) · [Course home](../README.md) · [Next module →](07-collaboration-workflows.md)

> **Goal:** run one repository against both hubs; watch remote-tracking branches move (and go stale); cause and cure a rejected push; and simulate a "GitHub outage" your project shrugs off.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — One repo, two hubs](#part-1--one-repo-two-hubs)
- [Part 2 — Watch the cache go stale (the heart of the lab)](#part-2--watch-the-cache-go-stale-the-heart-of-the-lab)
- [Part 3 — The rejected push (cause it, cure it)](#part-3--the-rejected-push-cause-it-cure-it)
- [Part 4 — Upstreams and ahead/behind fluency](#part-4--upstreams-and-aheadbehind-fluency)
- [Part 5 — The "GitHub outage" drill](#part-5--the-github-outage-drill)
- [Part 6 — Optional: one push, two hubs](#part-6--optional-one-push-two-hubs)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–05 done. Both platforms reachable (`./scripts/start.sh` if needed).


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — One repo, two hubs

1. Fresh repo with a little history:

   ```bash
   cd ~/git-course-labs
   mkdir sync-lab && cd sync-lab && git init
   echo "# Sync Lab" > README.md
   git add . && git commit -m "Initial commit"
   echo "alpha" > work.txt && git add . && git commit -m "Add work file"
   ```

2. Create empty repos named `sync-lab` on **both** platforms (no initialization), then wire and push:

   ```bash
   git remote add github  git@github.com:<your-username>/sync-lab.git
   git remote add forgejo forgejo-local:coursemaster/sync-lab.git
   git push -u github main          # upstream → github
   git push forgejo main            # forgejo addressed explicitly
   git remote -v
   git branch -vv                   # main tracks github/main
   git branch -a                    # note BOTH tracking refs: github/main, forgejo/main
   ```


[↑ Back to TOC](#table-of-contents)

## Part 2 — Watch the cache go stale (the heart of the lab)

Simulate "a teammate pushed" by editing directly on each platform's web UI.

1. **Track A (GitHub):** on the repo page, open `README.md` → ✏️ edit → add a line `Edited on GitHub.` → commit to `main` via the web UI.
2. Locally — *before fetching* — observe that Git knows nothing:

   ```bash
   git status            # "up to date with 'github/main'" — A LIE (a stale cache)
   git log --oneline github/main -1   # still the old tip
   ```

3. Refresh the map, look, then integrate:

   ```bash
   git fetch github
   git status                            # NOW: "behind 'github/main' by 1 commit"
   git log --oneline main..github/main   # exactly what arrived — look before merging
   git pull --rebase                     # integrate (a clean fast-forward here)
   ```

4. **Track B (Forgejo):** repeat the cycle on the other hub — but edit a *different file*: open `work.txt` in the web UI at `http://localhost:1920/coursemaster/sync-lab`, add a line `Edited on Forgejo.`, and commit to `main`. (Forgejo's `README.md` doesn't have the GitHub edit; editing it too would make both hubs change the same spot, which is a conflict — Module 05 territory, not this lab's point.) Then locally:

   ```bash
   git fetch forgejo
   git log --oneline main..forgejo/main  # the Forgejo commit you don't have
   git log --oneline forgejo/main..main  # the GitHub commit Forgejo doesn't have
   git merge --no-edit forgejo/main      # different files → clean merge commit
   ```

   Why merge and not `git pull --rebase forgejo main`? Your local `main` now contains the GitHub web commit, which is already **published** on GitHub. Rebasing onto `forgejo/main` would replay — rewrite — that published commit with a new hash, and GitHub's `main` would no longer be an ancestor of yours. A merge keeps every published commit as it is.

5. The hubs have now *diverged from each other* — and only you can reconcile them:

   ```bash
   git push github main && git push forgejo main
   git log --oneline github/main..forgejo/main   # empty
   git log --oneline forgejo/main..github/main   # empty — hubs equal again
   ```

   💡 Lesson: nothing synchronizes two remotes except a repo that pushes to both.


[↑ Back to TOC](#table-of-contents)

## Part 3 — The rejected push (cause it, cure it)

1. Create divergence: edit `README.md` on the **GitHub web UI** (append `line from the web`, commit to `main`) *and*, without fetching, commit a change to a different file locally:

   ```bash
   echo "line from local" >> work.txt
   git add . && git commit -m "Local change to work"
   ```

   The two commits touch different files, so integrating them is conflict-free. (Had both appended to the same file, the rebase below would stop with a conflict that you resolve as in Module 05, then `git rebase --continue`.)

2. Push and savor the rejection:

   ```bash
   git push github main
   ```

   ```
   ! [rejected]        main -> main (fetch first)
   ```

   Git is protecting the web-UI commit your push would have discarded.

3. The cure is integrate-then-push — never force:

   ```bash
   git pull --rebase                 # your unpublished commit replayed atop theirs
   git lg | head -5                  # linear: their commit, then yours
   git push github main
   git push forgejo main             # keep the second hub in step
   ```


[↑ Back to TOC](#table-of-contents)

## Part 4 — Upstreams and ahead/behind fluency

```bash
git branch -vv                                  # read the [github/main] pairing
git commit --allow-empty -m "Marker A"
git commit --allow-empty -m "Marker B"
git status                                      # "ahead of 'github/main' by 2"
git log --oneline github/main..main             # the exact 2 commits a push would send
git push github main && git push forgejo main
```

(`--allow-empty` creates a commit with no changes — handy for markers and tests.)


[↑ Back to TOC](#table-of-contents)

## Part 5 — The "GitHub outage" drill

Prove the distributed claim: lose a hub, lose nothing.

1. Pretend GitHub vanished. Your work continues against Forgejo alone:

   ```bash
   echo "work continues" >> work.txt
   git add . && git commit -m "Work during the outage"
   git push forgejo main
   ```

2. "GitHub returns." Re-synchronize from your repo — the surviving copies re-seed it:

   ```bash
   git push github main
   ```

3. Now the inverse — rebuild the *local* repo from a hub, proving clones are complete:

   ```bash
   cd ~/git-course-labs
   git clone forgejo-local:coursemaster/sync-lab.git sync-lab-reborn
   cd sync-lab-reborn && git log --oneline | wc -l    # full history
   cd .. && rm -rf sync-lab-reborn
   ```

✅ Three repositories, all complete, any one of which can restore the others. That's Module 01's promise, demonstrated.


[↑ Back to TOC](#table-of-contents)

## Part 6 — Optional: one push, two hubs

A remote can have *two push URLs* — one `git push` then updates both platforms:

```bash
cd ~/git-course-labs/sync-lab
git remote add all git@github.com:<your-username>/sync-lab.git      # fetch URL (and, for now, push URL)
# Once a remote has explicit push URLs, its fetch URL is no longer used for pushing,
# so add GitHub explicitly as well as Forgejo:
git remote set-url --add --push all git@github.com:<your-username>/sync-lab.git
git remote set-url --add --push all forgejo-local:coursemaster/sync-lab.git
git commit --allow-empty -m "Broadcast test"
git push all main                  # watch it push twice
git remote show all
```

💡 Neat for personal mirroring; teams usually prefer explicit pushes or forge-level mirroring (Forgejo can also *push-mirror to GitHub* — Repository Settings → Mirror Settings, if you want to explore).


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. `git status` said "up to date" in Part 2 while GitHub already had a new commit. Was status wrong?
2. What does `git fetch` change, and what does it never change?
3. Why was the push in Part 3 rejected, and why is `git push --force` the wrong cure?
4. After Part 2 step 4, `github/main` and `forgejo/main` pointed at different commits. What single entity in the whole system was capable of reconciling them?
5. A branch can have how many upstreams — and how does this course handle its two remotes?

<details>
<summary>Answers</summary>

1. Not wrong — precise: "up to date with `github/main`", the local *cache* of the remote, which was stale. Only `fetch` refreshes it.
2. It downloads new objects and moves remote-tracking refs (`github/*`); it never touches local branches, the index, or the working tree.
3. The remote had a commit you didn't have, so the update wasn't a fast-forward; force-pushing would have *erased* that commit. Integrate (`pull --rebase`), then push.
4. Your local repository — the only repo connected to both remotes. Hubs never talk to each other on their own.
5. Exactly one. The course sets upstream to `github` and addresses `forgejo` explicitly (`git push forgejo main`).

</details>

[← Theory](06-remotes-synchronization.md) · [Next module: Collaboration Workflows →](07-collaboration-workflows.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
