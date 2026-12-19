# Module 07 — Collaboration Workflows

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](06-remotes-synchronization.md) · [Course home](../README.md) · [Lab](07-collaboration-workflows-lab.md) · [Next →](08-tags-releases.md)

> **Level:** Intermediate · **Theory time:** ~70 min · **Lab time:** ~90 min

Git gives you the mechanics — branches, remotes, merges. A **workflow** is the social contract a team layers on top: who pushes where, how changes get reviewed, what `main` is allowed to contain. This module covers the pull request (the unit of collaboration on every modern forge), the fork model for open source, the three big branching strategies, and the enforcement tooling (protected branches, CODEOWNERS) that turns convention into guarantee. The lab is special: your private Forgejo lets you play *both* sides — author and reviewer, maintainer and contributor — with multiple accounts.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. The pull request](#1-the-pull-request)
  - [The lifecycle](#the-lifecycle)
  - [The three merge buttons](#the-three-merge-buttons)
- [2. Two collaboration topologies](#2-two-collaboration-topologies)
  - [Shared repository — for teams](#shared-repository--for-teams)
  - [Fork & pull — for open source / untrusted contributors](#fork--pull--for-open-source--untrusted-contributors)
- [3. Branching strategies — the big three](#3-branching-strategies--the-big-three)
  - [GitHub Flow — simple and continuous](#github-flow--simple-and-continuous)
  - [GitFlow — structured releases](#gitflow--structured-releases)
  - [Trunk-based development — maximum integration frequency](#trunk-based-development--maximum-integration-frequency)
  - [Choosing](#choosing)
- [4. Enforcement: protected branches & friends](#4-enforcement-protected-branches--friends)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Explain what a pull request is (and that it's a forge construct, not a Git one).
2. Run the full PR cycle: branch → push → open PR → review → update → merge — on GitHub and Forgejo.
3. Choose intelligently among the three PR merge methods (merge / squash / rebase).
4. Use the fork model and keep a fork synchronized with upstream.
5. Compare shared-repository, GitHub Flow, GitFlow, and trunk-based development — and pick per context.
6. Configure protected branches and understand review-enforcement features.


[↑ Back to TOC](#table-of-contents)

---

## 1. The pull request

A **pull request** (PR; GitLab says "merge request" — same thing) is a forge-hosted proposal: *"please merge branch X into branch Y"* — wrapped in a discussion thread, a rendered diff, line-by-line review comments, CI results, and an audit trail. Strip the UI away and the underlying Git is just two branches and the eventual merge; everything else lives in the forge's database (which is why none of it came along in Lab 01's mirror).

PRs matter because they institutionalize **review before integration**: a second pair of eyes on every change, knowledge spreading through the team as a side effect, and a written record of *why* every change was accepted — searchable years later.

### The lifecycle

```mermaid
sequenceDiagram
    participant A as "Author"
    participant F as "Forge (GitHub / Forgejo)"
    participant R as "Reviewer"
    A->>A: branch, commit, commit
    A->>F: push feature branch
    A->>F: open PR (title, description)
    F->>R: review requested
    R->>F: comments + request changes
    A->>A: fix, commit
    A->>F: push again (PR updates itself)
    R->>F: approve
    F->>F: merge (merge commit / squash / rebase)
    F->>F: delete feature branch
```

Practical craft that separates pleasant PRs from painful ones:

- **Small.** A 200-line PR gets a real review; a 2000-line PR gets "LGTM 👍". Stack large work as a series of small PRs.
- **The description is for the reviewer**: what, why, how to test, what's out of scope. Link the issue (`Fixes #42` auto-closes it on merge — both platforms).
- **Draft PRs** open the discussion before the work is finished — both platforms support marking a PR as draft/WIP.
- **Pushing more commits updates the PR automatically** — a PR tracks a *branch*, not a fixed set of commits.

### The three merge buttons

Every forge offers (at least) three ways to land an approved PR — this is Module 05's merge theory wearing a UI. The button labels differ per forge:

| Strategy | GitHub button | Forgejo option | Git equivalent | History result | Choose when |
|----------|---------------|----------------|----------------|----------------|-------------|
| **Merge commit** | *Create a merge commit* | *Create merge commit* | `git merge --no-ff` | Branch structure preserved; merge commit marks the landing | You value the record of "this set landed together" |
| **Squash** | *Squash and merge* | *Create squash commit* | `git merge --squash` + commit | One clean commit on main; branch's micro-history discarded | Branch history is "wip, fix typo, oops" noise (very common) |
| **Rebase** | *Rebase and merge* | *Rebase then fast-forward* | replay commits onto main, then fast-forward | Each branch commit lands individually, linear, no merge commit | Branch history is genuinely clean and worth keeping linear |

Forgejo adds three more options to the same drop-down: *Rebase then create merge commit* (replay, then a `--no-ff` merge — linear commits *and* a landing marker), *Fast-forward only* (only allowed when `main` hasn't moved), and *Manually merged* (marks a PR merged that you already merged on the command line).

⚠️ Squash and rebase both land **new commits**. A squash commit is obviously new; a rebase-merge replays your commits, so they get new SHAs whenever they have to be moved onto a newer `main` (GitHub's *Rebase and merge* always rewrites them). Either way, the commits on your local feature branch are no longer the ones on `main` — Git therefore can't see that the branch was merged, and `git branch -d` refuses to delete it (use `-D` once you've checked the PR is merged).

Teams usually standardize on one (squash is the most popular default in industry; both GitHub and Forgejo let admins restrict the options). After any of them, the feature branch is disposable — both platforms offer auto-delete-on-merge.


[↑ Back to TOC](#table-of-contents)

## 2. Two collaboration topologies

### Shared repository — for teams

Everyone has push access to one repo; collaboration happens through *branches* within it. `main` is protected (§4); features ride PRs from `feature/*` branches. This is the standard inside companies.

### Fork & pull — for open source / untrusted contributors

Contributors get **no push access** to the project. Instead each contributor **forks** it — a server-side copy under their own account — pushes branches to *their fork*, and opens PRs *across repositories* (fork's branch → upstream's main). Maintainers review and merge without ever granting write access. This topology is what made drive-by open-source contribution possible.

The contributor's two-remote setup (notice it's exactly the layout you've been practicing since Lab 02):

```mermaid
flowchart LR
    U["upstream<br/>(project repo — read only)"]
    O["your fork<br/>(your copy — read/write)"]
    L["local clone"]
    L -->|"git push origin feat"| O
    U -->|"git fetch upstream"| L
    O -.->|"PR: feat → upstream main"| U
```

```bash
# one-time setup after forking on the forge:
git clone git@github.com:you/project.git
cd project
git remote add upstream https://github.com/original/project.git

# keeping the fork current, forever after:
git fetch upstream
git switch main && git merge --ff-only upstream/main
git push origin main
```

(`--ff-only` here is a tripwire: if your `main` somehow grew its own commits, it fails loudly instead of creating a mess — keep fork mains pristine.)


[↑ Back to TOC](#table-of-contents)

## 3. Branching strategies — the big three

### GitHub Flow — simple and continuous

One eternal branch, `main`, always deployable. Everything else is a short-lived feature branch PR'd into it. Deploy on (or even before) merge.

```mermaid
gitGraph
    commit id: "m1"
    branch feature-a
    commit id: "a1"
    commit id: "a2"
    checkout main
    merge feature-a
    branch fix-b
    commit id: "b1"
    checkout main
    merge fix-b
    commit id: "deploy"
```

Fits: web services, SaaS, anything continuously deployed, most teams most of the time. **Default to this unless you have a reason not to.**

### GitFlow — structured releases

Two eternal branches — `main` (released code only) and `develop` (integration) — plus `feature/*` (off develop), `release/*` (stabilization), and `hotfix/*` (off main, emergency). Heavyweight and ceremonial, *appropriate* when you ship discrete versions and must maintain several at once (installed software, mobile apps, embedded).

```mermaid
gitGraph
    commit id: "v1.0" tag: "v1.0"
    branch develop
    commit id: "d1"
    branch feature-x
    commit id: "f1"
    checkout develop
    merge feature-x
    branch release-1.1
    commit id: "rc-fix"
    checkout main
    merge release-1.1 tag: "v1.1"
    checkout develop
    merge release-1.1
```

### Trunk-based development — maximum integration frequency

Everyone integrates into `main` (the *trunk*) at least daily — tiny PRs or, in high-trust teams, direct commits. Long-lived branches are banned; unfinished features hide behind **feature flags** (runtime toggles) instead of branches. Requires serious automated testing and CI (Module 13), and is the documented practice of elite-performing engineering organizations. Its insight applies everywhere: **the longer a branch lives, the more it costs to merge** — integrate early, integrate often.

### Choosing

| Context | Strategy |
|---------|----------|
| Web app, continuous deployment | GitHub Flow (or trunk-based as the team matures) |
| Versioned/installed software, parallel supported releases | GitFlow (or a slimmer release-branch scheme) |
| Strong CI culture, feature flags, high trust | Trunk-based |
| Open source with external contributors | Fork & pull, GitHub Flow inside |


[↑ Back to TOC](#table-of-contents)

## 4. Enforcement: protected branches & friends

Conventions decay; configuration doesn't. Both platforms let you make the workflow mechanically unbreakable on chosen branches:

| Protection | Effect | GitHub | Forgejo |
|------------|--------|:------:|:-------:|
| Block direct pushes | All changes must arrive via PR | ✓ | ✓ |
| Require approvals (N reviewers) | No merge without review | ✓ | ✓ |
| Require status checks (CI green) | No merge with failing tests (Module 13) | ✓ | ✓ |
| Block force-push / deletion | History on the branch is append-only | ✓ | ✓ |
| Restrict who may merge/push | Roles for releases | ✓ | ✓ |

On GitHub: repo **Settings → Branches → Branch protection rules** (or the newer Rulesets). On Forgejo: repo **Settings → Branches → Add protection** — and because the forge is *yours*, the lab has you configure it as the administrator, not just experience it as a user.

Two related mechanisms worth knowing:

- **CODEOWNERS** — a committed file mapping paths to reviewers (`/db/ @data-team`). Both platforms auto-request those reviewers on matching PRs. Where the file lives and how patterns are written differ: GitHub reads `CODEOWNERS` from `.github/`, the repo root or `docs/`, with gitignore-style patterns; Forgejo reads it from the repo root, `docs/` or `.forgejo/`, and its patterns are **regular expressions** (e.g. `^db/.*`). On GitHub, branch protection can additionally *require* a code-owner approval.
- **Issues ↔ PRs** — `Fixes #N` / `Closes #N` in a PR description closes the issue on merge, on both platforms; the cross-references build the project's paper trail.


[↑ Back to TOC](#table-of-contents)

## Summary

- A PR is a forge-level *proposal to merge branch X into Y* with review, discussion, and CI attached; pushing to the branch updates the PR.
- Three merge buttons = Module 05 mechanics: merge commit (`--no-ff`), squash, rebase. Teams standardize; squash is the common default.
- Shared-repo topology for teams; fork & pull for untrusted contributors (fork = your server-side copy; `upstream` remote keeps it fresh).
- Strategies: GitHub Flow (default), GitFlow (parallel releases), trunk-based (elite CI + feature flags). Short-lived branches always beat long-lived ones.
- Protected branches + CODEOWNERS turn the workflow from etiquette into mechanism — you'll configure both as a Forgejo admin.

**Next:** the [Module 07 lab](07-collaboration-workflows-lab.md) is the richest yet — full PR cycles on both platforms, a two-account review drama on your own forge, and branch protection that stops a forbidden push in its tracks.

[← Previous](06-remotes-synchronization.md) · [Next module: Tags & Releases →](08-tags-releases.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
