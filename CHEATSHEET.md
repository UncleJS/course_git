# Git Cheatsheet — Course Command Reference

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

Every command taught in this course, grouped by topic, with the module where it is covered in depth. Flags shown are the ones the course teaches — see `git help <command>` for the full set.

---

## Table of Contents

- [Setup & configuration *(Modules 00, 02)*](#setup--configuration-modules-00-02)
- [Creating & snapshotting *(Module 02)*](#creating--snapshotting-module-02)
- [Inspecting history *(Module 03)*](#inspecting-history-module-03)
- [Undoing & recovering *(Module 04)*](#undoing--recovering-module-04)
- [Branching & merging *(Module 05)*](#branching--merging-module-05)
- [Remotes & synchronization *(Module 06)*](#remotes--synchronization-module-06)
- [Collaboration *(Module 07)*](#collaboration-module-07)
- [Tags & releases *(Module 08)*](#tags--releases-module-08)
- [Rewriting history *(Module 09)*](#rewriting-history-module-09)
- [Advanced merging & cherry-picking *(Module 10)*](#advanced-merging--cherry-picking-module-10)
- [Debugging *(Module 11)*](#debugging-module-11)
- [Hooks & automation *(Module 12)*](#hooks--automation-module-12)
- [CI/CD *(Module 13)*](#cicd-module-13)
- [Submodules, subtrees & monorepos *(Module 14)*](#submodules-subtrees--monorepos-module-14)
- [Large files & maintenance *(Module 15)*](#large-files--maintenance-module-15)
- [Signing & security *(Module 16)*](#signing--security-module-16)
- [Internals & plumbing *(Module 17)*](#internals--plumbing-module-17)
- [Course lab-environment scripts *(Module 00)*](#course-lab-environment-scripts-module-00)

## Setup & configuration *(Modules 00, 02)*

| Command | Description |
|---------|-------------|
| `git --version` | Show the installed Git version. |
| `git config --global user.name "<name>"` | Set the author name recorded in every commit you make. |
| `git config --global user.email "<email>"` | Set the author email recorded in commits. |
| `git config --global init.defaultBranch main` | Make new repositories start on `main`. |
| `git config --global core.editor "<editor>"` | Editor used for commit messages, interactive rebase, etc. |
| `git config --global pull.rebase true` | How `git pull` reconciles diverged branches: rebase (course default; Module 06). `false` = merge. |
| `git config --global pull.ff only` | Alternative: `git pull` only fast-forwards and refuses on divergence. |
| `git config --list --show-origin` | Show all effective config values and which file each comes from. |
| `git config --global alias.<name> "<command>"` | Create a shorthand alias (e.g., `alias.st status`). |
| `git help <command>` / `git <command> --help` | Open the full manual page for a command. |
| `ssh-keygen -t ed25519 -C "<comment>"` | Generate an SSH keypair for authenticating to GitHub/Forgejo. |
| `ssh -T git@github.com` | Test SSH authentication to GitHub. |
| `ssh -T -p 1921 git@localhost` | Test SSH authentication to the local Forgejo. |


[↑ Back to TOC](#table-of-contents)

## Creating & snapshotting *(Module 02)*

| Command | Description |
|---------|-------------|
| `git init` | Create a new, empty repository in the current directory. |
| `git status` / `git status -s` | Show working tree state (short form with `-s`). |
| `git add <path>` | Stage file contents into the index for the next commit. |
| `git add -A` | Stage all changes (new, modified, deleted) in the whole repo. |
| `git add -p` | Interactively stage individual hunks within files. |
| `git commit -m "<msg>"` | Record the staged snapshot as a commit. |
| `git commit` | Commit, opening the editor for a full subject + body message. |
| `git commit -a -m "<msg>"` | Stage all *tracked* modified files and commit in one step. |
| `git rm <file>` | Delete a file and stage the deletion. |
| `git rm --cached <file>` | Untrack a file but keep it on disk (pair with `.gitignore`). |
| `git mv <old> <new>` | Rename/move a file and stage the change. |
| `.gitignore` | Patterns of files Git must never track (one per line). |
| `git check-ignore -v <path>` | Explain which ignore rule matches a path. |


[↑ Back to TOC](#table-of-contents)

## Inspecting history *(Module 03)*

| Command | Description |
|---------|-------------|
| `git log` | Full commit history of the current branch. |
| `git log --oneline --graph --all` | Compact graph of every branch — the course's go-to view. |
| `git log -p` | History with the full patch (diff) of each commit. |
| `git log --stat` | History with per-file change statistics. |
| `git log --since/--until/--author/--grep` | Filter history by date, author, or message text. |
| `git log <A>..<B>` | Commits reachable from B but not from A. |
| `git log <A>...<B>` | Commits in either A or B but not both (symmetric difference). |
| `git log -- <path>` | History limited to commits touching a path. |
| `git log --follow <file>` | Path-limited history that follows renames. |
| `git diff` | Working tree vs index (what you *could* stage). |
| `git diff --staged` | Index vs HEAD (what you *would* commit). |
| `git diff <A> <B>` | Difference between any two commits/branches. |
| `git diff <A>...<B>` | Changes on B since it diverged from A (what a PR/compare view shows). |
| `git diff --word-diff` | Word-level instead of line-level diff. |
| `git show <rev>` | Show a commit's metadata and patch (also works on tags/blobs). |
| `git blame <file>` | Who last changed each line, in which commit. |
| `git blame -L <start>,<end> <file>` | Blame only a range of lines. |
| `git shortlog -sn` | Commit counts per author. |
| Revision syntax: `HEAD~2`, `HEAD^`, `main@{yesterday}`, `:/text` | Address commits relative to others, by reflog time, or by message. |


[↑ Back to TOC](#table-of-contents)

## Undoing & recovering *(Module 04)*

| Command | Description |
|---------|-------------|
| `git restore <file>` | ⚠️ Discard working-tree changes to a file (from index). |
| `git restore --staged <file>` | Unstage a file (index ← HEAD); working tree untouched. |
| `git restore --staged --worktree <file>` | ⚠️ Reset a file in both index and working tree to HEAD. |
| `git restore --source <rev> <file>` | Bring back a file's content from any commit. |
| `git commit --amend` | Replace the last *unpushed* commit (fix message or add a forgotten file). |
| `git reset --soft <rev>` | Move HEAD/branch; keep index and working tree. |
| `git reset --mixed <rev>` *(default)* | Move HEAD/branch and reset index; keep working tree. |
| `git reset --hard <rev>` | ⚠️ Move HEAD/branch, reset index *and* working tree. |
| `git revert <rev>` | Make a *new* commit that undoes an old one — history-safe. |
| `git revert -m 1 <merge>` | Revert a merge commit, keeping mainline parent 1. |
| `git stash` / `git stash push -m "<msg>"` | Shelve uncommitted changes onto the stash stack. |
| `git stash -u` | Stash including untracked files. |
| `git stash list` / `git stash show -p` | List stashes / show a stash's diff. |
| `git stash pop` / `git stash apply` | Re-apply latest stash (pop also drops it). |
| `git stash branch <name>` | Create a branch where the stash was made and apply it there. |
| `git stash drop` / `git stash clear` | ⚠️ Delete one / all stashes (a dropped stash's printed hash can be re-applied until gc). |
| `git reflog` | Journal of every place HEAD has been — your safety net. |
| `git clean -nd` / `git clean -fd` | Preview / ⚠️ delete untracked files and dirs. |


[↑ Back to TOC](#table-of-contents)

## Branching & merging *(Module 05)*

| Command | Description |
|---------|-------------|
| `git branch` / `git branch -a` | List local / all (incl. remote-tracking) branches. |
| `git branch <name>` | Create a branch pointing at HEAD (doesn't switch). |
| `git switch <name>` | Switch to a branch. |
| `git switch -c <name>` | Create and switch in one step. |
| `git switch --detach <rev>` | Inspect an arbitrary commit (detached HEAD). |
| `git branch -d <name>` / `-D` | Delete a merged branch / ⚠️ force-delete unmerged. |
| `git branch -m <old> <new>` | Rename a branch. |
| `git merge <branch>` | Merge a branch into the current one (FF or 3-way). |
| `git merge --no-ff <branch>` | Force a merge commit even when fast-forward is possible. |
| `git merge --ff-only <branch>` | Merge only if it's a fast-forward; fail otherwise. |
| `git merge --abort` | Bail out of a conflicted merge, restoring pre-merge state. |
| `git merge --squash <branch>` | Stage the branch's combined changes as one pending commit. |
| `git restore --ours/--theirs <path>` | During a conflict: take one side of a file wholesale (then `git add`). |
| `git diff --cached --check` | Before committing a merge: find leftover conflict markers in what you staged. |
| `git log --merge -p` | During a conflict: the commits from both sides that touch the conflicted files. |
| `git config --global merge.conflictStyle zdiff3` | Show the base version in conflict markers too. |
| `git mergetool` | Launch a configured visual conflict-resolution tool. |
| `git branch --merged` / `--no-merged` | Which branches are already / not yet merged into HEAD. |
| `git rev-parse <branch>` | The commit a branch points at (works with loose refs, `packed-refs` and reftable). |


[↑ Back to TOC](#table-of-contents)

## Remotes & synchronization *(Module 06)*

| Command | Description |
|---------|-------------|
| `git clone <url>` | Copy a remote repository, set up `origin`. |
| `git clone --depth 1 <url>` | Shallow clone — recent history only. |
| `git remote -v` | List remotes and their URLs. |
| `git remote add <name> <url>` | Add another remote (labs use both `github` and `forgejo`). |
| `git remote set-url <name> <url>` | Change a remote's URL. |
| `git remote set-url --add --push <name> <url>` | Add a push URL; once set, only the listed push URLs are pushed to. |
| `git remote rename <old> <new>` | Rename a remote (and its tracking refs). |
| `git remote show <name>` | Remote details: URLs, branches, upstream pairings. |
| `git remote remove <name>` | Remove a remote. |
| `git fetch <remote>` | Download new commits/refs; touch nothing local. |
| `git fetch --all --prune` | Fetch every remote, dropping deleted remote branches. |
| `git pull` | `fetch` + integrate into the current branch. On diverged branches Git refuses until `pull.rebase` or `pull.ff` is set ("Need to specify how to reconcile divergent branches"). |
| `git pull --rebase` / `--no-rebase` / `--ff-only` | One-off choice: rebase your local commits on top / merge / fast-forward only. |
| `git push <remote> <branch>` | Upload commits to a remote branch. |
| `git push -u <remote> <branch>` | Push and set the upstream tracking relationship. |
| `git push --force-with-lease` | ⚠️ Force-push, but refuse if the remote moved since you fetched. |
| `git push --force-with-lease --force-if-includes` | ⚠️ Same, and also refuse if you never integrated the remote's commits (guards against background fetches). |
| `git push <remote> --delete <branch>` | Delete a remote branch. |
| `git branch -vv` | Show local branches with upstream and ahead/behind counts. |
| `git branch -u <remote>/<branch>` / `--unset-upstream` | Set / remove the current branch's upstream. |


[↑ Back to TOC](#table-of-contents)

## Collaboration *(Module 07)*

| Command | Description |
|---------|-------------|
| `git request-pull <start> <url>` | Generate a textual pull request (email workflows). |
| `gh pr create` *(GitHub CLI, optional)* | Open a pull request from the terminal. |
| `git fetch <remote> pull/<N>/head:<branch>` | Check out GitHub PR #N locally. |
| `git fetch forgejo refs/pull/<N>/head:<branch>` | Check out a Forgejo PR locally. |
| Platform concepts | Forks, pull/merge requests, reviews, draft PRs, protected branches, CODEOWNERS. |


[↑ Back to TOC](#table-of-contents)

## Tags & releases *(Module 08)*

| Command | Description |
|---------|-------------|
| `git tag` / `git tag -l "v1.*"` | List tags (optionally by pattern). |
| `git tag <name>` | Lightweight tag — a bare pointer to a commit. |
| `git tag -a <name> -m "<msg>"` | Annotated tag — full object with tagger, date, message. |
| `git tag -a <name> <rev>` | Tag an older commit retroactively. |
| `git push <remote> <tag>` / `--tags` | Tags are not pushed by default — push explicitly (`--tags` also sends lightweight tags). |
| `git push --follow-tags` | Push the branch plus annotated tags reachable from it. |
| `git config --global push.followTags true` | Make every push behave like `--follow-tags`. |
| `git tag -d <name>` | Delete a local tag. |
| `git push <remote> --delete <tag>` | ⚠️ Delete a remote tag. |
| `git describe` / `git describe --tags` | Name the current commit relative to the nearest annotated tag / any tag (incl. lightweight). |
| `git describe --tags --dirty` | Same, with `-dirty` appended if there are uncommitted changes. |


[↑ Back to TOC](#table-of-contents)

## Rewriting history *(Module 09)*

| Command | Description |
|---------|-------------|
| `git commit --amend` | ⚠️ Replace the last commit (message and/or content). |
| `git commit --amend --no-edit` | Amend content, keep the message. |
| `git rebase <base>` | ⚠️ Replay current branch's commits onto another base. |
| `git rebase -i <base>` | ⚠️ Interactive: pick/reword/edit/squash/fixup/drop commits. |
| `git commit --fixup <rev>` | Mark a commit as a fixup of an earlier one. |
| `git rebase -i --autosquash <base>` | Auto-order fixup! commits into the todo list. |
| `git rebase --onto <new> <old> <branch>` | Transplant a branch from one base to another. |
| `git rebase --continue/--abort/--skip` | Drive a rebase through conflicts. |
| `git rebase --update-refs` | Move stacked-branch refs along during a rebase. |
| **Golden rule** | Never rebase commits that others may have built on. |


[↑ Back to TOC](#table-of-contents)

## Advanced merging & cherry-picking *(Module 10)*

| Command | Description |
|---------|-------------|
| `git cherry-pick <rev>` | Apply one commit's change as a new commit here. |
| `git cherry-pick <A>..<B>` | Cherry-pick a range — commits after A up to B (A itself excluded; use `<A>^..<B>` to include it). |
| `git cherry-pick -x <rev>` | Append "(cherry picked from …)" provenance to the message. |
| `git merge -X ours` / `-X theirs` | Auto-resolve *conflicting hunks only* toward a side. |
| `git merge -s ours <branch>` | ⚠️ Record a merge but take *none* of their changes. |
| `git config rerere.enabled true` | Record/replay conflict resolutions (rerere). |
| `git restore --ours/--theirs <path>` | During conflict: take one side of a file wholesale (older spelling: `git checkout --ours/--theirs`). |
| `git diff --check` / `git diff --cached --check` | Find leftover conflict markers / whitespace errors in the working tree / staged changes. |
| `git merge-base <A> <B>` | The common ancestor commit two branches merge from. |
| `git range-diff <base> <old-tip> <new-tip>` | Compare two versions of a patch series (also: `git range-diff <old-tip>...<new-tip>`). |


[↑ Back to TOC](#table-of-contents)

## Debugging *(Module 11)*

| Command | Description |
|---------|-------------|
| `git bisect start` / `bad` / `good <rev>` | Binary-search history for the commit that broke things. |
| `git bisect run <script>` | Automate bisect with a test script: exit 0 = good, 125 = skip (can't test), 1–127 except 125 = bad; 128+ aborts. |
| `git bisect reset` | End the bisect session, return to where you were. |
| `git log -S "<string>"` | Pickaxe: commits that add/remove a string. |
| `git log -G "<regex>"` | Commits whose patch has an added or removed line matching a regex. |
| `git log -L <start>,<end>:<file>` | History of a specific line range. |
| `git grep "<pattern>" <rev>` | Search file contents at any commit. |
| `git blame -w -C <file>` | Blame ignoring whitespace, following copied code. |
| `git fsck --lost-found` | Find dangling objects (implies `--no-reflogs`, so commits held only by the reflog count as lost too) — recover lost work. |


[↑ Back to TOC](#table-of-contents)

## Hooks & automation *(Module 12)*

| Command | Description |
|---------|-------------|
| `.git/hooks/<hook>` | Executable scripts Git runs at lifecycle points. |
| `pre-commit`, `commit-msg`, `pre-push` | Client-side hooks: lint, message policy, last-gate checks. |
| `pre-receive`, `update`, `post-receive` | Server-side hooks: enforce policy at the forge. |
| `git config core.hooksPath <dir>` | Use a versioned, shared hooks directory. |
| `git commit --no-verify` | ⚠️ Skip client-side hooks (server hooks can't be skipped). |


[↑ Back to TOC](#table-of-contents)

## CI/CD *(Module 13)*

| Concept | Description |
|---------|-------------|
| `.github/workflows/*.yml` | GitHub Actions workflow definitions. |
| `.forgejo/workflows/*.yml` | Forgejo Actions workflows (same YAML dialect). |
| `on: push` / `on: pull_request` | Events that trigger a workflow. |
| `on: workflow_dispatch` | Allow starting a workflow by hand from the forge UI. |
| `runs-on: <label>` | Picks the runner by label; a Forgejo job only runs if a registered runner offers that label. |
| Required status checks | Branch-protection setting: a PR can't merge until the named CI jobs pass. |
| Runner registration | `forgejo-runner register` connects the course's runner container to your forge. |


[↑ Back to TOC](#table-of-contents)

## Submodules, subtrees & monorepos *(Module 14)*

| Command | Description |
|---------|-------------|
| `git submodule add <url> <path>` | Embed another repo at a pinned commit. |
| `git submodule update --init --recursive` | Clone/checkout all submodules to their pinned commits. |
| `git clone --recurse-submodules <url>` | Clone with submodules in one step. |
| `git submodule update --remote` | Move submodules to the latest commit of their tracked branch (then commit the new pin). |
| `git submodule status` | Pinned commit and state of each submodule. |
| `git submodule deinit <path>` | Unregister a submodule and empty its working tree (before `git rm <path>`). |
| `git submodule foreach '<cmd>'` | Run a command inside each submodule. |
| `git subtree add --prefix <dir> <url> <ref> --squash` | Vendor a repo *into* your history instead. |
| `git subtree pull/push --prefix <dir> <url> <ref>` | Sync a subtree with its upstream. |
| `git sparse-checkout set <paths>` | Materialize only part of a big working tree. |
| `git clone --filter=blob:none <url>` | Partial clone — fetch blobs lazily on demand. |


[↑ Back to TOC](#table-of-contents)

## Large files & maintenance *(Module 15)*

| Command | Description |
|---------|-------------|
| `git lfs install` | Enable LFS filters for your user. |
| `git lfs track "*.psd"` | Store matching files via LFS pointers (writes `.gitattributes`). |
| `git lfs ls-files` / `git lfs status` | What LFS is managing. |
| `git lfs migrate import --include="*.bin"` | ⚠️ Rewrite history moving past blobs into LFS. |
| `git gc` / `git gc --aggressive` | Pack loose objects, prune garbage. |
| `git maintenance start` | Enable scheduled background maintenance. |
| `git maintenance unregister` | Remove the repo from scheduled maintenance. |
| `git count-objects -vH` | Repository object/pack size statistics. |
| `git filter-repo` *(external tool)* | ⚠️ Rewrite history at scale (remove secrets/large files). |


[↑ Back to TOC](#table-of-contents)

## Signing & security *(Module 16)*

| Command | Description |
|---------|-------------|
| `git config --global gpg.format ssh` | Sign with your SSH key instead of GPG. |
| `git config --global user.signingkey <key>` | Which key signs your commits/tags. |
| `git config --global commit.gpgsign true` | Sign every commit automatically. |
| `git commit -S` / `git tag -s <name> -m "<msg>"` | Sign one commit / create a signed tag. |
| `git log --show-signature` / `git verify-commit <rev>` | Verify signatures locally. |
| `git verify-tag <tag>` | Verify a signed tag. |
| `git config --global gpg.ssh.allowedSignersFile <file>` | Trusted SSH signing keys; required for verifying SSH signatures locally. |
| Platform concepts | Verified badges, allowed-signers, protected branches, secret scanning, key rotation after a leak. |


[↑ Back to TOC](#table-of-contents)

## Internals & plumbing *(Module 17)*

| Command | Description |
|---------|-------------|
| `git cat-file -t <oid>` / `-p <oid>` | Type / pretty-print any object in the database. |
| `git hash-object -w <file>` | Compute (and store) a blob's object ID. |
| `git ls-tree <rev>` | List a tree object's entries. |
| `git rev-parse <rev>` | Resolve any revision expression to a full OID. |
| `git update-ref <ref> <oid>` | ⚠️ Move a ref by hand — how branches really work. |
| `git symbolic-ref HEAD` | Show what HEAD points at. |
| `git write-tree` / `git commit-tree` | Build trees and commits from the index by hand. |
| `git ls-files -s` | Show the index (stage) contents with modes and OIDs. |
| `git verify-pack -v <pack>` | Inspect a packfile's contents and deltas. |
| `git worktree add <path> <branch>` | Extra working trees from one repository. |
| `git worktree list` / `remove` | Manage linked worktrees. |
| `.gitattributes` | Per-path rules: line endings, diff drivers, LFS, export-ignore. |


[↑ Back to TOC](#table-of-contents)

---

## Course lab-environment scripts *(Module 00)*

Run these from the course root (your clone of this repository). Every option and failure mode is documented in [scripts/README.md](scripts/README.md).

| Script | Description |
|--------|-------------|
| `scripts/install.sh` | Install Quadlet units, create named volumes, pull images, write `.env`. |
| `scripts/install.sh --with-runner` | Also install the Forgejo Actions runner (needed from Module 13). |
| `scripts/build.sh` | Pull/refresh images and validate the Quadlet units. |
| `scripts/rebuild.sh` | Build, then restart the running stack. |
| `scripts/start.sh` | Start the pod; wait until Forgejo answers on port 1920. |
| `scripts/stop.sh` | Stop the pod; all data persists in named volumes. |
| `scripts/restart.sh` | Stop + start with a health wait. |
| `scripts/uninstall.sh` | Stop the services; remove containers, pod and images. Keeps the data volumes and the Quadlet unit files. |
| `scripts/uninstall.sh --purge` | ⚠️ Also delete the named volumes — all forge data. |
| `scripts/uninstall.sh --remove-quadlets` | Also remove the unit files from `~/.config/containers/systemd/`. |
| `scripts/uninstall.sh --yes` | Skip the confirmation prompt (combine with the flags above). |

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
