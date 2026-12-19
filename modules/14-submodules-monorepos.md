# Module 14 — Submodules, Subtrees & Monorepos

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](13-ci-cd-platforms.md) · [Course home](../README.md) · [Lab](14-submodules-monorepos-lab.md) · [Next →](15-large-files-maintenance.md)

> **Level:** Advanced · **Theory time:** ~60 min · **Lab time:** ~60 min

Sooner or later one repository isn't enough — or is too much. A project depends on a library developed elsewhere; a company debates one giant repo versus hundreds of small ones; a 20-GB working tree strains laptops. This module covers Git's composition tools — **submodules** (pin another repo at a commit) and **subtrees** (absorb another repo's content) — and the scale tools that make huge repos livable: **sparse-checkout**, **shallow clones**, and **partial clones**. Plus the architectural debate (monorepo vs polyrepo) those tools serve.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. Submodules — pinning, not merging](#1-submodules--pinning-not-merging)
  - [The three facts that prevent every submodule disaster](#the-three-facts-that-prevent-every-submodule-disaster)
- [2. Subtrees — absorbing instead of pinning](#2-subtrees--absorbing-instead-of-pinning)
- [3. Monorepo vs polyrepo — the architecture the tools serve](#3-monorepo-vs-polyrepo--the-architecture-the-tools-serve)
- [4. Big-repo survival tools](#4-big-repo-survival-tools)
  - [`sparse-checkout` — omit working-tree *files* (full history kept)](#sparse-checkout--omit-working-tree-files-full-history-kept)
  - [Shallow clone (`--depth`) — omit *old history*](#shallow-clone---depth--omit-old-history)
  - [Partial clone (`--filter`) — omit *blob content*, fetch lazily](#partial-clone---filter--omit-blob-content-fetch-lazily)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Add, clone, update, and remove submodules — and explain the detached-HEAD pin model that confuses everyone.
2. Avoid the classic submodule failure modes (forgotten `--recurse`, unpushed inner commits).
3. Use subtree as the no-tooling-for-consumers alternative; choose between them per case.
4. Articulate the monorepo/polyrepo trade-offs honestly.
5. Tame huge repos with `sparse-checkout`, `--depth`, and `--filter=blob:none`, and know which to use when.


[↑ Back to TOC](#table-of-contents)

---

## 1. Submodules — pinning, not merging

A **submodule** embeds repository B inside repository A *by reference*: A records (1) B's URL in a committed `.gitmodules` file and (2) **one exact commit of B** in A's tree. A never contains B's history — just a pointer that says "at this commit of A, B stands at *exactly* `abc123`".

```bash
git submodule add forgejo-local:coursemaster/libgreet.git vendor/libgreet
git status      # two changes: .gitmodules + the new path
git commit -m "Add libgreet as submodule"
```

```mermaid
flowchart LR
    subgraph "superproject (repo A)"
        G[".gitmodules<br/>(url + path)"]
        P["tree entry: vendor/libgreet<br/>= commit abc123 (a 'gitlink')"]
    end
    B[("repo B<br/>full history, hosted elsewhere")]
    P -->|"pins exactly"| B
```

The pin is the whole point: builds are **reproducible** (checkout of A always yields the same B) and upgrades are **deliberate, reviewable commits** in A. The same pin is also the source of every submodule complaint, because it means:

### The three facts that prevent every submodule disaster

1. **Clones don't fetch submodules by default.** A fresh `git clone` of A leaves `vendor/libgreet` *empty*. Either clone with `--recurse-submodules` or run the magic incantation after:

   ```bash
   git submodule update --init --recursive
   ```

2. **Submodules check out in detached HEAD — at the pinned commit, on purpose.** The superproject says "commit `abc123`", not "branch main" — so that's what `git submodule update` (and `clone --recurse-submodules`) checks out (Module 05's inspection mode, used architecturally). The one exception: right after `git submodule add`, the submodule is an ordinary fresh clone, still on its default branch; the detached state appears in every later clone/update. Updating the dependency = going *into* the submodule, checking out something newer, then committing the new pin in the superproject:

   ```bash
   cd vendor/libgreet && git fetch && git checkout v2.1.0 && cd ../..
   git add vendor/libgreet
   git commit -m "Bump libgreet to v2.1.0"
   ```

3. **Pulling the superproject doesn't update submodule *content*.** `git pull` updates the *pin*; the directory stays at the old checkout until `git submodule update` (or configure `submodule.recurse true` to make pull/checkout do it automatically). Diagnose mismatches with `git submodule status` (`+` = checked-out commit differs from the pin).

⚠️ The one genuinely dangerous mistake: **committing inside the submodule and pushing only the superproject.** A's new pin now references a commit of B that exists *only on your machine* — every teammate's `submodule update` fails. Always push the submodule first (or `git push --recurse-submodules=on-demand`, or set it in config). 

Day-to-day helpers:

```bash
git submodule status                         # pins vs checkouts, at a glance
git submodule update --remote vendor/libgreet  # move pin to the branch tip (then commit)
git submodule foreach 'git fetch --all'      # run anything across all submodules
git diff --submodule=log                     # superproject diffs show inner commit logs
```

Removing one (the un-obvious sequence): `git submodule deinit -f <path>`, `git rm <path>`, commit — then `rm -rf .git/modules/<name>` to delete the submodule's cached repository, which Git keeps so it could restore the submodule later (`<name>` is the name in `.gitmodules`, usually the path).


[↑ Back to TOC](#table-of-contents)

## 2. Subtrees — absorbing instead of pinning

`git subtree` takes the opposite bet: **copy B's content into A's history** under a prefix, optionally squashed. (It ships in Git's `contrib/`: Debian/Ubuntu include it in the `git` package, but on Fedora/RHEL it is a separate `git-subtree` package. If `git subtree` says "not a git command", install that.)

```bash
git subtree add --prefix vendor/libgreet forgejo-local:coursemaster/libgreet.git main --squash
git subtree pull --prefix vendor/libgreet <url> main --squash   # take upstream updates
git subtree push --prefix vendor/libgreet <url> contrib-branch  # send local fixes back
```

After `subtree add`, repository A is *just a repository* — the vendored code is ordinary committed content. Which yields the decision table:

| | Submodule | Subtree |
|--|-----------|---------|
| What A stores | a pointer (gitlink) + URL | B's actual content in A's history |
| Clone experience | extra steps (`--recurse…`) — **every consumer must know** | nothing — it's just files |
| Repo size | A stays small | A grows by B (squash limits it) |
| Upgrading B | explicit pin bump (clean, reviewable) | `subtree pull` (merge-ish, can conflict) |
| Editing B from A | inside the submodule, push to B's repo | edit in place; `subtree push` extracts |
| Tooling burden | on **every clone/CI** forever | on the **one maintainer** who syncs |
| Best for | actively co-developed components; big dependencies; strict provenance | vendoring a lib consumers shouldn't think about; absorbing a small repo permanently |

Rule of thumb: **subtree when consumers should be oblivious; submodule when the boundary itself matters.** And often, neither — a *package manager* (npm, cargo, go modules…) with a lockfile is the right home for ordinary dependencies; submodules shine specifically when you co-develop the dependency or there's no registry to use.


[↑ Back to TOC](#table-of-contents)

## 3. Monorepo vs polyrepo — the architecture the tools serve

**Polyrepo** (one repo per service/library) is the default that emerges naturally. Boundaries are crisp, access control is per-repo, clones are small, each repo's history is *about* one thing. The tax: **cross-cutting changes** — an API change touching 5 services = 5 PRs, hand-coordinated versions and merge order; dependency version skew accumulates; code discovery fragments across the org.

**Monorepo** (many projects, one repo — Google, Meta, and Microsoft-scale practitioners) inverts it: one clone, one history, **atomic cross-project commits** (the API change and all its callers in *one* reviewable commit), one dependency version for everyone, universal `git grep`. The tax: scale (the repo grows without bound — §4's tools exist for this), CI must compute *what changed* to avoid testing the world per push, and forge permissions are repo-granular, so internal boundaries need CODEOWNERS (Module 07) rather than access control.

```mermaid
flowchart TB
    subgraph "Polyrepo"
        A1["svc-auth"]
        A2["svc-billing"]
        A3["lib-common"]
        A1 -.->|"depends on v1.2"| A3
        A2 -.->|"depends on v1.4 (skew!)"| A3
    end
    subgraph "Monorepo"
        M["one repo<br/>auth/ + billing/ + common/<br/>one version of everything,<br/>atomic cross-cutting commits"]
    end
```

There is no universally right answer; there is a right *question*: **where do your changes cut?** If most changes stay within one component, polyrepo friction is rarely felt. If they routinely span components, every spanning change pays the polyrepo coordination tax — and a monorepo (with investment in CI selectivity and the tools below) pays off. Submodules sit between the stools — a "meta-repo of submodules" simulates a monorepo poorly and is the most regretted of the three patterns.


[↑ Back to TOC](#table-of-contents)

## 4. Big-repo survival tools

Three independent dials, distinguishable by *what* they omit:

### `sparse-checkout` — omit working-tree *files* (full history kept)

```bash
git sparse-checkout set services/auth libs/common   # working tree shrinks to these dirs
git sparse-checkout list                            # current scope
git sparse-checkout add services/billing            # widen
git sparse-checkout disable                         # everything back
```

You have all of history; you just *materialize* only the directories you work on. Since Git 2.37, `set` uses **cone mode** by default: you name directories (not glob patterns), and files at the repository root are always included. The monorepo dev's daily driver — a 30-GB working tree becomes 300 MB while `log`/`diff`/`blame` over everything still work.

### Shallow clone (`--depth`) — omit *old history*

```bash
git clone --depth 1 <url>      # only the latest commit's worth of history
```

Tiny and fast, but a genuinely **truncated** repo (and `--depth` implies `--single-branch`: you get only the default branch, unless you add `--no-single-branch`): `log` stops at the bottom, `bisect`/`blame` lose their past, and some operations against the missing history misbehave. Right for **CI jobs and throwaway builds** (clone, build, discard); wrong as a working repo. (`git fetch --unshallow` converts to a full clone later.)

### Partial clone (`--filter`) — omit *blob content*, fetch lazily

```bash
git clone --filter=blob:none <url>    # all commits & trees, NO file contents until needed
```

The modern sweet spot: you get the **complete commit graph** (log/bisect/merge all behave normally), but file contents download on demand as checkouts/diffs touch them. First operations on cold paths stutter (network fetch); everything else feels like a full clone at a fraction of the initial cost. For huge repos: partial clone + sparse-checkout together is the configuration that scales — and both forges (GitHub, Forgejo) serve the filtered protocol.

| Tool | Omits | History intact? | Best for |
|------|-------|-----------------|----------|
| sparse-checkout | working-tree files | ✓ full | monorepo daily work |
| `--depth 1` | old commits | ✗ truncated | CI / disposable clones |
| `--filter=blob:none` | blob contents (lazy) | ✓ full graph | huge repos, real work |


[↑ Back to TOC](#table-of-contents)

## Summary

- Submodule = committed *pin* (gitlink + `.gitmodules`): reproducible, deliberate upgrades; clone with `--recurse-submodules` / `update --init`; detached HEAD inside is by design; **push the inner repo first**.
- Subtree = absorbed content: zero burden on consumers, heavier on the maintainer; prefer package managers for ordinary dependencies.
- Monorepo buys atomic cross-cutting changes and one-version-of-everything at the cost of scale tooling; polyrepo buys crisp boundaries at the cost of coordination taxes. Decide by where changes cut.
- Scale dials: sparse-checkout (files), `--depth` (history — CI only), `--filter=blob:none` (lazy blobs — the modern default for big repos).

**Next:** the [Module 14 lab](14-submodules-monorepos-lab.md) — build a superproject + library pair on your forge, hit the classic submodule traps deliberately, convert to subtree, and benchmark all three clone modes. Then: large *files* (a different problem than large *repos*).

[← Previous](13-ci-cd-platforms.md) · [Next module: Large Files & Maintenance →](15-large-files-maintenance.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
