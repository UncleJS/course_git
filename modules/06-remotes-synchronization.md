# Module 06 — Remotes & Synchronization

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](05-branching-merging.md) · [Course home](../README.md) · [Lab](06-remotes-synchronization-lab.md) · [Next →](07-collaboration-workflows.md)

> **Level:** Intermediate · **Theory time:** ~60 min · **Lab time:** ~60 min

Until now your repositories have lived alone. This module connects them to the world: **remotes** (other repositories your repo can exchange commits with), **remote-tracking branches** (your local, read-only bookmarks of where remote branches were), and the verbs **clone, fetch, pull, push**. The distributed model from Module 01 stops being theory here — you'll run one local repository synchronized with *two* independent hubs, GitHub and your Forgejo, and see that neither is special.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. Remotes: bookmarks to other repositories](#1-remotes-bookmarks-to-other-repositories)
- [2. Remote-tracking branches — your local map of elsewhere](#2-remote-tracking-branches--your-local-map-of-elsewhere)
- [3. Fetch, pull, push — the three verbs](#3-fetch-pull-push--the-three-verbs)
  - [`git fetch` — download, change nothing of yours](#git-fetch--download-change-nothing-of-yours)
  - [`git pull` — fetch + integrate, in one step](#git-pull--fetch--integrate-in-one-step)
  - [`git push` — publish your commits](#git-push--publish-your-commits)
- [4. Upstreams — the pairing that makes bare `git push` work](#4-upstreams--the-pairing-that-makes-bare-git-push-work)
- [5. Transport protocols, one more time](#5-transport-protocols-one-more-time)
- [6. The course's standard two-remote layout](#6-the-courses-standard-two-remote-layout)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Add, inspect, rename, and remove remotes; explain what `origin` is (and isn't).
2. Explain remote-tracking branches (`origin/main`) and how they differ from local branches.
3. Use `fetch`, `pull` (merge and rebase flavors), and `push` with a correct mental model of each.
4. Set upstreams and read ahead/behind status; recover when a push is rejected.
5. Operate one repo against multiple remotes — the course's two-platform setup.


[↑ Back to TOC](#table-of-contents)

---

## 1. Remotes: bookmarks to other repositories

A **remote** is nothing more than a *named URL* stored in your repo's config:

```bash
git remote add origin git@github.com:ada/project.git
git remote -v                      # list names and URLs (fetch + push)
git remote set-url origin <new>    # repoint a name
git remote rename origin github    # rename
git remote remove old-mirror       # forget one
git remote show origin             # live summary: branches, sync state
```

**`origin` is just a default name** — what `git clone` happens to call the place you cloned from. It has zero special powers. This course deliberately uses *two* remotes with meaningful names, `github` and `forgejo`, partly to destroy the superstition that `origin` is magic.

When you clone, three things happen: the full history is copied, a remote named `origin` is configured pointing back at the source, and the default branch is checked out with tracking set up (§4):

```bash
git clone git@github.com:ada/project.git           # → ./project
git clone forgejo-local:coursemaster/project.git p2  # any URL, any directory name
```


[↑ Back to TOC](#table-of-contents)

## 2. Remote-tracking branches — your local map of elsewhere

After a clone or fetch, `git branch -a` shows entries like `remotes/origin/main`. These **remote-tracking branches** are the most misunderstood objects in Git, so precisely:

> `origin/main` is a *local*, *read-only* pointer recording **where `main` was on `origin` the last time you talked to it.**

It is not the remote's live state (the remote may have moved since), and it is not your `main`. It's a cached map. You never commit to it; only `fetch`/`pull`/`push` move it. The three-pointer picture for one logical branch:

| Pointer | Lives | Moves when |
|---------|-------|-----------|
| `main` | your repo | you commit / reset |
| `origin/main` | your repo | you fetch/pull/push |
| `main` on the server | the remote | anyone pushes |

Two diagnostic commands turn this model into daily practice:

```bash
git branch -vv        # each local branch: upstream + "ahead 2, behind 1"
git log --oneline main..origin/main   # what they have that I don't
git log --oneline origin/main..main   # what I have that they don't (≈ what push sends)
```


[↑ Back to TOC](#table-of-contents)

## 3. Fetch, pull, push — the three verbs

```mermaid
sequenceDiagram
    participant L as "your repo (main, origin/main)"
    participant R as "remote repo (main)"
    L->>R: git fetch
    R-->>L: new commits + ref positions
    Note over L: origin/main updated.<br/>Your main untouched.
    L->>L: git merge / git rebase origin/main (the 2nd half of pull)
    L->>R: git push
    Note over R: remote main updated (ff only,<br/>unless forced)
```

### `git fetch` — download, change nothing of yours

```bash
git fetch origin            # update all origin/* tracking branches
git fetch --all --prune     # all remotes; drop tracking refs for deleted branches
```

Fetch is **always safe**. It downloads new commits into your object database and moves the remote-tracking pointers — your branches, index, and working tree are untouched. This makes *fetch-then-look* the professional rhythm: `git fetch`, `git log main..origin/main`, decide, *then* integrate. You can fetch on a whim; nothing can break.

### `git pull` — fetch + integrate, in one step

`git pull` is exactly `git fetch` followed by integrating `origin/<branch>` into your current branch. If only the remote moved, that is a simple fast-forward. If **both** sides have new commits (the branches have *diverged*), there is a fork in the road, and modern Git (2.33.1 and later) makes you choose a direction. With nothing configured, a pull on diverged branches stops with:

```
hint: You have divergent branches and need to specify how to reconcile them.
hint: You can do so by running one of the following commands sometime before
hint: your next pull:
hint:
hint:   git config pull.rebase false  # merge
hint:   git config pull.rebase true   # rebase
hint:   git config pull.ff only       # fast-forward only
...
fatal: Need to specify how to reconcile divergent branches.
```

The three choices:

- **Merge** (`pull.rebase false`, or `git pull --no-rebase` once): creates a merge commit "Merge branch 'main' of …". Honest, but litters history with sync-noise merges.
- **Rebase** (`pull.rebase true`, or `git pull --rebase` once): replays *your* unpushed commits on top of the fetched ones — linear history, no noise merge. This is the polite choice for everyday work on shared branches. (Rebase mechanics in depth: Module 09. Short version: rewriting your own *unpushed* commits is always fine.)
- **Fast-forward only** (`pull.ff only`, or `git pull --ff-only` once): refuses whenever the branches have diverged, so you integrate by hand. Strict and predictable.

Set your preference once and stop thinking about it. You already did this in Module 00:

```bash
git config --global pull.rebase true     # this course's recommendation
```

> 💡 If a `pull` surprises you mid-conflict and you panic: `git merge --abort` (or `git rebase --abort`) returns you to the pre-pull state. Fetch-then-look avoids the surprise entirely.

### `git push` — publish your commits

```bash
git push github main             # send main's new commits to remote github
git push -u github main          # …and remember the pairing (see §4)
git push github --delete stale   # delete a remote branch
git push --all github            # every local branch (rarely what you want)
```

Push updates the remote branch **only if the move is a fast-forward** — i.e. the remote hasn't moved since your last fetch. Otherwise:

```
! [rejected]  main -> main (fetch first)
```

This rejection is Git protecting your teammates' work, and the fix is never force — it's *integrate first*:

```bash
git pull --rebase      # (or fetch + merge) — now your work sits atop theirs
git push               # fast-forward again, accepted
```

⚠️ `git push --force` overwrites the remote unconditionally — it can erase others' commits. The only force you should ever type is `--force-with-lease` (refuses if the remote moved since you fetched), and only on branches that are yours alone — full etiquette in Module 09. Add `--force-if-includes` (`git push --force-with-lease --force-if-includes`) to close the lease's loophole: a background `git fetch` (from an IDE, say) updates your tracking ref, so a plain lease would pass even though you never looked at the new commits. `--force-if-includes` also checks that those commits are part of your local branch history.


[↑ Back to TOC](#table-of-contents)

## 4. Upstreams — the pairing that makes bare `git push` work

An **upstream** links a local branch to a remote branch, so `git pull`/`git push`/`git status` know their counterpart without arguments:

```bash
git push -u github main          # push AND set upstream: main ↔ github/main
git branch -u forgejo/main       # change the pairing later
git branch --unset-upstream      # remove it
```

With the upstream set, `git status` gains the famous lines — *"Your branch is ahead of 'github/main' by 2 commits"* — which (remember §2) are computed against the *cached* tracking ref: run `git fetch` first or the numbers are stale.

A branch can have only **one** upstream — relevant for this course, where every lab repo has two remotes. Convention for the course: upstream points at `github`, and pushes to `forgejo` name the remote explicitly (`git push forgejo main`). Mild friction, valuable lesson: *push is always per-remote; nothing synchronizes hubs except you* (or a mirror — see the lab).


[↑ Back to TOC](#table-of-contents)

## 5. Transport protocols, one more time

| | SSH | HTTPS |
|--|-----|-------|
| URL shape | `git@github.com:user/repo.git` / `forgejo-local:user/repo.git` | `https://github.com/user/repo.git` / `http://localhost:1920/user/repo.git` |
| Auth | keypair (Module 00) | token (GitHub: PAT; Forgejo: access token) |
| Course usage | **default for pushing** | read-only clones, CI |

One subtlety worth knowing: a remote can have distinct fetch and push URLs. `git remote set-url --push <remote> <url>` replaces the push URL, which enables setups like "fetch from upstream, push to my fork" (Module 07). `git remote set-url --add --push <remote> <url>` *adds* a push URL; once a remote has explicit push URLs, the fetch URL is no longer used for pushing, so list every target (including the original one) to get "one push updates two hubs" (the lab tries it).


[↑ Back to TOC](#table-of-contents)

## 6. The course's standard two-remote layout

From this module on, every lab repo looks like this:

```mermaid
flowchart LR
    L["local repo<br/>branch: main<br/>tracking: github/main, forgejo/main"]
    GH["GitHub<br/>github.com/you/repo"]
    FJ["Forgejo<br/>localhost:1920/coursemaster/repo"]
    L -->|"git push github main"| GH
    L -->|"git push forgejo main"| FJ
    GH -->|"git fetch github"| L
    FJ -->|"git fetch forgejo"| L
```

The deeper point, stated once more because the lab will make you *feel* it: your local repo, GitHub's copy, and Forgejo's copy are **three equal repositories**. "GitHub is down" is an inconvenience, not an outage, when your project's history exists in three places and any of them can re-seed the others.


[↑ Back to TOC](#table-of-contents)

## Summary

- A remote = a named URL; `origin` is a convention, not a privilege. This course uses `github` and `forgejo`.
- `origin/main` is your local cached pointer to the remote's `main` as of last contact — read-only, moved by fetch/pull/push.
- **Fetch** is always safe (download + update cache); **pull** = fetch + integrate. On diverged branches modern Git refuses until you choose merge (`pull.rebase false`), rebase (`pull.rebase true` — the course's recommendation) or fast-forward only (`pull.ff only`); **push** publishes, fast-forward only.
- Rejected push → integrate first (`pull --rebase`), push again. Force only `--force-with-lease` (plus `--force-if-includes`), only on private branches.
- `-u` sets the one upstream per branch; other remotes are addressed explicitly.

**Next:** the [Module 06 lab](06-remotes-synchronization-lab.md) — divergence, rejection, and recovery, staged deliberately across both platforms. Then Module 07 turns remotes into *collaboration*.

[← Previous](05-branching-merging.md) · [Next module: Collaboration Workflows →](07-collaboration-workflows.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
