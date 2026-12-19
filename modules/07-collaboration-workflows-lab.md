# Lab 07 — Collaboration Workflows

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](07-collaboration-workflows.md) · [Course home](../README.md) · [Next module →](08-tags-releases.md)

> **Goal:** run complete pull-request cycles on both platforms; on your own forge, play a two-person team (author + reviewer) with two accounts; configure branch protection as an admin and watch it block you; try all three merge methods.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — Track A: a PR on GitHub](#part-1--track-a-a-pr-on-github)
- [Part 2 — Track B: a two-person team on your Forgejo](#part-2--track-b-a-two-person-team-on-your-forgejo)
- [Part 3 — Branch protection (admin power)](#part-3--branch-protection-admin-power)
- [Part 4 — Fork & pull (open-source topology, on your forge)](#part-4--fork--pull-open-source-topology-on-your-forge)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–06 done. Forgejo running.


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — Track A: a PR on GitHub

1. Create a repo `pr-lab` on GitHub **with** "Add a README" checked this time, and clone it:

   ```bash
   cd ~/git-course-labs
   git clone git@github.com:<your-username>/pr-lab.git
   cd pr-lab
   ```

2. Branch, change, push:

   ```bash
   git switch -c feature/greeting
   echo 'echo "Hello from the feature branch"' > greet.sh
   git add . && git commit -m "Add greeting script"
   echo 'echo "Goodbye"' >> greet.sh
   git add . && git commit -m "Add farewell line"
   git push -u origin feature/greeting
   ```

3. Open the PR: GitHub shows a "Compare & pull request" banner — click it (or **Pull requests → New**). Base: `main`, compare: `feature/greeting`. Write a real description: *what* and *why* and *how to test*. Create.

4. Review your own PR (solo mode): **Files changed** tab → hover a line → **＋** → leave a comment like "should this say Hello, world?" → **Start a review** → Submit.

5. Respond as the author — push an update and watch the PR absorb it:

   ```bash
   sed -i 's/Hello from the feature branch/Hello, world/' greet.sh
   git add . && git commit -m "Address review: standard greeting"
   git push
   ```

   Refresh the PR: three commits now, the comment thread can be resolved.

6. Merge with **Squash and merge** (note the editable combined message — clean it up), tick **Delete branch**. Then locally:

   ```bash
   git switch main && git pull
   git lg | head -5        # ONE squashed commit on main; micro-history gone
   git fetch --prune       # drops origin/feature/greeting (deleted on the server)
   git branch -d feature/greeting   # refuses: "not fully merged"
   git branch -D feature/greeting   # delete anyway — the work is safely on main
   ```

   Why does `-d` refuse? It only deletes branches whose commits are reachable from your current branch (or their upstream). The squash created one *new* commit on `main` with the same content; your three original commits were never merged, so to Git they look like unmerged work. Confirm the PR is merged on the forge, then use `-D`.


[↑ Back to TOC](#table-of-contents)

## Part 2 — Track B: a two-person team on your Forgejo

Your private forge lets you do what GitHub solo can't: a real reviewer who isn't you.

1. **Create a second account.** Log out of Forgejo (or use a private browser window) → **Register**: username `devtwo`, any email (e.g. `devtwo@local.test`), password. This simulates your teammate.

2. **Grant access.** Back as `coursemaster`: create a new repo `pr-lab` (initialize with README ✓). Then **Settings → Collaborators → add `devtwo`** with *Write* permission (shared-repository topology: teammates push branches, `main` will be protected in Part 3).

3. As **coursemaster**, clone and open a PR:

   ```bash
   cd ~/git-course-labs
   git clone forgejo-local:coursemaster/pr-lab.git forgejo-pr-lab
   cd forgejo-pr-lab
   git switch -c feature/config
   printf 'timeout: 30\nretries: 3\n' > config.yml
   git add . && git commit -m "Add service configuration"
   git push -u origin feature/config
   ```

   In the Forgejo UI: the repo page shows the new branch with a **New Pull Request** button → base `main` ← `feature/config` → write the description → create. Under **Reviewers** on the right, request `devtwo`.

4. **Switch hats — review as devtwo** (the private window): open the PR → **Files Changed** → click a line number → comment ("retries: 3 seems low for production?") → **Finish Review → Request changes**. Observe the PR is now blocked-by-review in the UI.

5. **Back as coursemaster** — respond and update:

   ```bash
   sed -i 's/retries: 3/retries: 5/' config.yml
   git add . && git commit -m "Raise retries per review"
   git push
   ```

6. **As devtwo**: re-review → **Approve**. **As coursemaster**: merge — choose **Create merge commit** this time, delete the branch. Locally `git pull` and inspect: `git lg` shows the two-parent merge commit (compare with Part 1's squash!).


[↑ Back to TOC](#table-of-contents)

## Part 3 — Branch protection (admin power)

1. As `coursemaster` on Forgejo: `pr-lab` → **Settings → Branches → Add new rule**, protected branch name pattern `main`. Set at minimum:
   - **Push**: choose *Disable push* (no direct pushes to `main`, not even by admins of the repo)
   - **Required approvals**: `1`
   - **Block merge on rejected reviews**: ✓

   Leave *Enable merge allowlist* off: that separate setting limits *who may press the merge button*, which this lab doesn't need. (Labels can vary slightly between Forgejo versions; older ones say "whitelist" instead of "allowlist".)

2. Try to break the law:

   ```bash
   cd ~/git-course-labs/forgejo-pr-lab
   git switch main
   echo "sneaky direct change" >> README.md
   git add . && git commit -m "Sneak onto main"
   git push
   ```

   ✅ **Rejected by the server** — read the message; this is a server-side rule (a pre-receive check — Module 12 shows you the mechanism). Clean up your local lawbreaking:

   ```bash
   git reset --hard origin/main
   ```

3. Do it properly — branch, push, PR, devtwo approves, merge. Friction, but exactly the friction that keeps `main` reviewable.

4. **Track A note:** the same settings live in GitHub repo **Settings → Branches** (or Rulesets). If you have a private GitHub repo to spare, replicate the rule and repeat step 2 there — same rejection, different forge.


[↑ Back to TOC](#table-of-contents)

## Part 4 — Fork & pull (open-source topology, on your forge)

Forgejo forks work exactly like GitHub's — practice the whole dance locally.

1. As **devtwo** (web): open `coursemaster/pr-lab` → **Fork** → fork to `devtwo/pr-lab`. (devtwo could have *zero* permissions on the original — that's the point of forks.)

2. As devtwo on the CLI — clone the fork, wire `upstream`:

   ```bash
   cd ~/git-course-labs
   git clone http://localhost:1920/devtwo/pr-lab.git devtwo-fork   # HTTP clone; push will ask for devtwo's credentials
   cd devtwo-fork
   git remote add upstream http://localhost:1920/coursemaster/pr-lab.git
   git remote -v
   ```

3. Contribute from the fork:

   ```bash
   git switch -c docs/usage
   echo "## Usage: see config.yml" >> README.md
   git add . && git commit -m "Document configuration usage"
   git push -u origin docs/usage     # authenticate as devtwo
   ```

4. Open the cross-repo PR (web, as devtwo): from `devtwo/pr-lab` → New Pull Request — notice base `coursemaster/pr-lab:main` ← head `devtwo/pr-lab:docs/usage`. Create. As **coursemaster**: review, approve, then choose **Rebase then fast-forward** in the merge drop-down (the third strategy — linear, no merge commit). Note that this rebase-style landing can give the commit a new SHA on `main`; compare `git log -1 docs/usage` in `devtwo-fork` with the commit on `coursemaster/pr-lab` after the next step. If they differ, `git branch -d docs/usage` will refuse for the same reason as in Part 1.

5. devtwo keeps the fork fresh:

   ```bash
   git fetch upstream
   git switch main && git merge --ff-only upstream/main
   git push origin main
   ```

✅ You have now executed all three merge methods (squash, merge commit, rebase), both topologies, and both roles. Compare the three landings: `git lg` in each repo tells three different history stories.


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. Which parts of a PR live in Git, and which live only in the forge's database?
2. The squash-merge in Part 1 versus the merge commit in Part 2 — what did each preserve, and what did each discard?
3. Why could the server reject your push in Part 3 when nothing in *your local repo* forbade it?
4. In fork & pull, why does the maintainer never need to grant contributors write access?
5. Your fork's `main` accidentally got a direct commit. Why will `git merge --ff-only upstream/main` now fail, and what is it protecting?

<details>
<summary>Answers</summary>

1. In Git: the branches, the commits, the eventual merge commit. Forge-only: the PR object, description, review comments, approvals, CI status, the merge-button choice.
2. Squash kept a single clean change and discarded the branch's commit-by-commit history; the merge commit preserved every branch commit plus the two-parent structure, at the cost of a busier graph.
3. Branch protection is enforced server-side at push time (a pre-receive policy) — the server is the authority on its own refs; local Git can't know or override it.
4. Contributors push to *their own fork* and propose changes via cross-repo PRs; the maintainer pulls changes in via merge, so write access to the project repo never leaves the team.
5. `main` and `upstream/main` have diverged, so a fast-forward is impossible; `--ff-only` fails loudly rather than silently creating a merge commit in a branch that should mirror upstream exactly.

</details>

[← Theory](07-collaboration-workflows.md) · [Next module: Tags & Releases →](08-tags-releases.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
