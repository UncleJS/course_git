# Module 15 — Large Files & Repo Maintenance

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](14-submodules-monorepos.md) · [Course home](../README.md) · [Lab](15-large-files-maintenance-lab.md) · [Next →](16-signing-security.md)

> **Level:** Advanced · **Theory time:** ~55 min · **Lab time:** ~60 min

Module 01 promised that Git keeps every version of everything forever. For text, that promise is nearly free; for binaries, it is a debt that compounds: every clone of your repo carries every version of every PSD, MP4, and `.bin` anyone ever committed — *deleting the file doesn't help*. This module explains why, introduces **Git LFS** (the standard fix) on both GitHub and Forgejo, covers history surgery for when the damage is already done (`git lfs migrate`, plus awareness of `git filter-repo`), and finishes with repository maintenance: what `gc` actually does, `git maintenance`, and how to measure a repo's health.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. Why big binaries hurt](#1-why-big-binaries-hurt)
- [2. Git LFS — pointers in history, content on demand](#2-git-lfs--pointers-in-history-content-on-demand)
- [3. Diagnosing a bloated repo](#3-diagnosing-a-bloated-repo)
- [4. History surgery — `lfs migrate` and `filter-repo`](#4-history-surgery--lfs-migrate-and-filter-repo)
- [5. Maintenance — packfiles, `gc`, and `git maintenance`](#5-maintenance--packfiles-gc-and-git-maintenance)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Explain precisely why large binaries hurt Git (and why deletion doesn't undo it).
2. Set up Git LFS, track patterns, and explain the pointer-file mechanism honestly — including its costs.
3. Diagnose what's bloating a repository (`count-objects`, `rev-list --disk-usage`, biggest-blob hunting).
4. Use `git lfs migrate` to rewrite history safely (and know when `git filter-repo` is the right tool), with the full coordination checklist.
5. Run and schedule maintenance (`gc`, `git maintenance`) and explain packfiles' role.


[↑ Back to TOC](#table-of-contents)

---

## 1. Why big binaries hurt

Three compounding facts:

1. **Snapshots keep every version.** A 50 MB asset edited 40 times ≈ 2 GB of object store. Git's delta compression (packfiles, §5) rescues *text* — but compiled/compressed binaries (images, video, archives) barely delta: most edits rewrite most bytes.
2. **Clones fetch all of history.** Every CI job, every new teammate downloads all 40 versions — of a file whose old versions nobody will ever open.
3. **Deleting the file changes nothing.** `git rm big.bin` removes it from *new* snapshots; the 40 old versions remain reachable from old commits, forever, in every clone. The only true removal is **history rewriting** (§4) — with all of Module 09's Golden-Rule consequences.

The moral: large-binary decisions are *architecture*, made cheaply at the start (`.gitattributes`, day one) or expensively later (history surgery + team-wide coordination).


[↑ Back to TOC](#table-of-contents)

## 2. Git LFS — pointers in history, content on demand

[Git LFS](https://git-lfs.com) (Large File Storage) restores Git's economics by changing *what gets stored in history*: tracked files are replaced — transparently, via Git's filter mechanism — by tiny **pointer files**, while the real content goes to a separate LFS store on the server. Checkout downloads only the versions you actually check out.

```mermaid
flowchart LR
    W["working tree:<br/>design.psd (50 MB)"] -->|"git add (clean filter)"| H["history stores:<br/>pointer file (~130 bytes)<br/>oid sha256:abc… size 52428800"]
    H -->|"git checkout (smudge filter)"| W
    H -.->|"content by oid"| S[("LFS store<br/>on the forge")]
```

Setup (once per machine, then per repo):

```bash
git lfs install                      # wire the clean/smudge filters into your git config
git lfs track "*.psd" "*.mp4"        # writes patterns into .gitattributes
git add .gitattributes               # COMMIT THIS — it's how clones know
git add design.psd && git commit -m "Add design (LFS)"
```

From then on it's just Git — `add`, `commit`, `push` as ever; LFS uploads content alongside the push. Inspection tools:

```bash
git lfs ls-files                     # what LFS manages at this commit
git lfs status                       # LFS view of the index
git cat-file -p HEAD:design.psd      # peek: history really contains a pointer text
git lfs env                          # endpoints and config
```

Both platforms speak the protocol natively. GitHub meters LFS storage and bandwidth per account; the free allowance and paid tiers change over time, so check [GitHub's LFS billing docs](https://docs.github.com/en/billing/managing-billing-for-your-products/managing-billing-for-git-large-file-storage/about-billing-for-git-large-file-storage) rather than trusting a number in a course. **Your Forgejo** has no quota unless an admin turns on its optional quota feature; by default the limit is your disk. The lab forge has its LFS server enabled and stores LFS objects on the `course-git-forgejo-data` volume, where you can look at them directly.

Honest costs before you adopt LFS: it's an extra dependency for **every clone** (a teammate without `git-lfs` gets pointer files where assets should be); offline work is weaker (history holds pointers, not content — `git lfs fetch --all` to prefetch); and the LFS store is *outside* your Git object database (server backups must cover it explicitly). Rule of thumb: **source stays in Git; compiled artifacts go to releases/registries (Modules 08/13); big *source assets* (media, models, datasets that belong to the project) go to LFS — tracked by pattern from day one.**


[↑ Back to TOC](#table-of-contents)

## 3. Diagnosing a bloated repo

Before treatment, measurement:

```bash
git count-objects -vH                          # object count + pack size, human units
git rev-list --disk-usage --objects --all      # total bytes of reachable objects
git rev-list --objects --all \
  | git cat-file --batch-check='%(objecttype) %(objectname) %(objectsize) %(rest)' \
  | awk '/^blob/ {print $3, $4}' | sort -rn | head -10    # the 10 biggest blobs ever committed
git log --oneline --follow -- path/to/biggest.bin          # who/when (then: why?)
```

That biggest-blobs pipeline is the workhorse: it surveys *all of history* (not the working tree — remember, deletion hides nothing) and names the files worth migrating or excising.


[↑ Back to TOC](#table-of-contents)

## 4. History surgery — `lfs migrate` and `filter-repo`

When the damage is committed, two tools rewrite history at scale. ⚠️ Both are **mass rebases of everything**: every commit from the first touched one onward gets a new hash. Module 09's Golden Rule applies at maximum intensity.

```bash
# Move existing committed binaries into LFS, across all history:
git lfs migrate import --include="*.psd,*.zip" --everything

# Remove paths from history entirely (the leak/bloat scalpel; external tool):
git filter-repo --invert-paths --path secrets.env --path assets/old-videos/
```

**`filter-repo` is awareness-only in this course**: the lab does not run it, because it is a separate tool (not part of Git or Git LFS) that the course does not require. If you need it for real, know three things first:

- It is the maintained successor to `filter-branch`; Git's own docs warn you away from the old tool.
- It refuses to run unless the repo is a **fresh clone** (a safety check against destroying your only copy). `--force` overrides that check; use it only on a throwaway copy.
- It **removes the `origin` remote** when it finishes, so you cannot push the rewritten history to the old place by accident. You add the remote back on purpose (step 3 of the checklist).

For "a secret landed in history", rewriting is the second half of the response; the first half is *rotate the secret* (Module 16).

**The coordination checklist** — the rewrite is the easy 10 %:

1. Announce a freeze; merge or note all open PRs (their bases will die).
2. Fresh clone, rewrite, verify (`git log`, sizes, spot-check files, biggest-blobs pipeline again).
3. Force-push all branches and tags to a **new or emptied** remote; old PRs/refs on the forge may still pin old objects — on your own Forgejo you can wipe and re-push cleanly; on GitHub, support can run GC or you migrate to a fresh repo.
4. **Every collaborator re-clones.** Not pulls — *re-clones*. Any old clone that pushes resurrects the old history.
5. Rotate any secrets involved regardless (step 4 of *someone else's* clone is not under your control).


[↑ Back to TOC](#table-of-contents)

## 5. Maintenance — packfiles, `gc`, and `git maintenance`

Normal operation leaves two kinds of slack: **loose objects** (every `add`/`commit` writes objects as individual files at first) and **unreachable objects** (orphans from rebases, resets, expired stashes). Maintenance consolidates:

- **Packfiles** — `gc` repacks loose objects into a single `.pack` with **delta compression** (similar blobs stored as base + diffs — here, at storage level, deltas finally appear in Git; Module 17 dissects the format). Result: dramatically smaller and faster than thousands of loose files.
- **Pruning** — unreachable objects older than the grace period (default two weeks — your reflog safety net, Module 04) are deleted.

```bash
git gc                       # routine: repack + prune expired
git gc --aggressive          # rare: recompute deltas from scratch (slow; for after history surgery)
git maintenance run          # modern entry point: incremental tasks
git maintenance start        # ★ register scheduled background upkeep (hourly/daily) for this repo
git maintenance unregister   # stop scheduling upkeep for this repo
git maintenance stop         # remove the scheduler entries entirely (all repos)
```

`git maintenance start` is the modern answer for big working repos: scheduled incremental tasks (commit-graph updates, prefetch, loose-object batching) keep the repo permanently near-optimal so you never need a heroic `gc`. Forges run equivalent housekeeping server-side. Forgejo's admin area exposes it instance-wide under **Site Administration → Dashboard → Maintenance operations** (the lab pushes the button).

⚠️ **`git maintenance start` changes your machine, not only the repo.** On Linux with systemd it writes systemd **user** timer and service units (under `~/.config/systemd/user/`) and enables them, and it adds the repo path to `maintenance.repo` in your **global** Git config (`~/.gitconfig`). These outlive the repo: deleting the folder does not remove them. Clean up with `git maintenance unregister` inside the repo (removes it from the global list), and `git maintenance stop` once no repo needs scheduled upkeep (removes the timers). Check what is registered with `git config --global --get-all maintenance.repo`.

💡 Related speed lever for huge histories: the **commit-graph** file (maintenance writes it) accelerates `log --graph`, `merge-base`, reachability — free performance, no behavior change.


[↑ Back to TOC](#table-of-contents)

## Summary

- Binaries hurt because snapshots×clones×(no real deltas) compounds — and `git rm` doesn't touch history. Decide file policy on day one (`.gitattributes`).
- LFS swaps history-stored content for pointer files; content lives server-side, downloaded per checkout. `lfs install` + `lfs track` + commit `.gitattributes`. Costs: a universal clone dependency, weaker offline, separate backup surface.
- Diagnose with `count-objects -vH` and the biggest-blobs pipeline over `--all` history.
- Repair with `lfs migrate import` (or, outside this course, `filter-repo`) — then the checklist: freeze, fresh-clone rewrite, force-push everything, **everyone re-clones**, rotate secrets.
- `gc` repacks (delta compression) and prunes; `git maintenance start` keeps working repos healthy continuously, but installs user timers and global config, so `unregister`/`stop` when done; forges housekeep server-side.

**Next:** the [Module 15 lab](15-large-files-maintenance-lab.md) — bloat a repo on purpose, measure it, adopt LFS on both forges (and inspect the pointer with your own eyes), then excise history and watch the bytes vanish. Then: cryptographic trust — signing.

[← Previous](14-submodules-monorepos.md) · [Next module: Signing & Security →](16-signing-security.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
