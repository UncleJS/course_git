# Module 01 — Why Version Control?

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](00-course-setup.md) · [Course home](../README.md) · [Lab](01-why-version-control-lab.md) · [Next →](02-git-fundamentals.md)

> **Level:** Beginner · **Theory time:** ~45 min · **Lab time:** ~30 min

Before learning *how* Git works, it pays to understand *why* it exists — what problem class version control solves, how four decades of tools attacked that problem, and why a distributed design ultimately won. This module is the only one in the course that is mostly history and concepts; everything after it is hands-on. Don't skip it: the concepts here (repository, revision, centralized vs distributed, snapshot vs delta) are the vocabulary of every later module.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. The problem: humans, time, and change](#1-the-problem-humans-time-and-change)
- [2. Three generations of version control](#2-three-generations-of-version-control)
- [3. Deltas vs snapshots — the storage insight](#3-deltas-vs-snapshots--the-storage-insight)
- [4. So what is a "repository", precisely?](#4-so-what-is-a-repository-precisely)
- [5. What version control is *not*](#5-what-version-control-is-not)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Describe the problems version control solves beyond "backup".
2. Trace the evolution: local → centralized → distributed version control.
3. Explain the difference between delta-based and snapshot-based storage.
4. Articulate why Git's design (content-addressed snapshots, cheap branching, full local history) displaced its predecessors.
5. Place forges (GitHub, Forgejo, GitLab…) correctly in the picture: services *around* Git, not part of it.


[↑ Table of Contents](#table-of-contents)

---

## 1. The problem: humans, time, and change

Every non-trivial piece of work that lives in files — code, configuration, documentation, a thesis, infrastructure definitions — accumulates *change*. Without tooling, people manage change the way you've probably seen (or done):

```
report.docx
report-v2.docx
report-v2-final.docx
report-v2-final-REALLY-FINAL-jacos-edits.docx
```

This "copy-and-rename" scheme fails on every axis that matters:

- **What changed between v2 and final?** Nobody knows. You'd have to diff by eye.
- **Why did it change?** No record of intent. The most important question in any codebase — *why is this line here?* — is unanswerable.
- **Who changed it?** Anonymous.
- **Can two people work at once?** Only by emailing copies around and merging by hand — the infamous "whose copy is the real one?" problem.
- **Can I try something risky?** Only by making yet another full copy.

A **version control system (VCS)** is a database of change. It records *snapshots of your files over time*, each annotated with author, date, and a message explaining intent, and gives you tools to compare, restore, branch, and merge those snapshots. The benefits compound:

1. **Fearlessness.** Anything can be undone, so experiments are cheap. (Module 04 is devoted to undoing.)
2. **Archaeology.** `git blame` and `git log` answer *who/when/why* for every line. (Modules 03 and 11.)
3. **Parallelism.** Branches let many lines of work proceed simultaneously and merge later. (Module 05.)
4. **Collaboration at scale.** Thousands of strangers co-developing the Linux kernel is a version-control achievement before it is anything else. (Modules 06–07.)
5. **Automation hooks.** A precise record of "what changed" is the trigger point for tests, builds, and deployments. (Modules 12–13.)


[↑ Table of Contents](#table-of-contents)

## 2. Three generations of version control

### Generation 1 — local (RCS, 1982)

The earliest tools, like **RCS** (Revision Control System), versioned *single files on a single machine*. RCS kept a hidden file of *deltas* — reverse diffs from the latest version — so it could reconstruct any historical revision. It introduced ideas that survive today (check-in, revision numbers, log messages) but had no concept of a project-wide snapshot, and collaboration meant sharing a filesystem.

### Generation 2 — centralized (CVS 1990, Subversion 2000, Perforce)

**Centralized VCSs (CVCS)** put the project's entire history in *one repository on one server*. Developers `checkout` a working copy of the latest revision, edit, and `commit` back to the server.

```mermaid
flowchart TB
    S[("Central server<br/>full history lives ONLY here")]
    A["Alice's working copy<br/>(latest files only)"]
    B["Bob's working copy<br/>(latest files only)"]
    C["Carol's working copy<br/>(latest files only)"]
    A <-->|"checkout / commit"| S
    B <-->|"checkout / commit"| S
    C <-->|"checkout / commit"| S
```

This was a huge advance — finally one authoritative history, real concurrent development, project-wide revisions (Subversion's great improvement over CVS's per-file versioning). But the architecture has structural weaknesses:

- **Single point of failure.** Server down → nobody can commit, diff against history, or look at logs. Server disk dies without backups → the project's entire history dies with it.
- **Network-bound.** Nearly every interesting operation (`log`, `diff` against an old revision, `commit`) is a server round-trip. On a slow link, history is molasses.
- **Expensive branching.** In CVS/SVN practice, branches were heavyweight and merges so painful that teams avoided them, funneling everyone onto one trunk and one workflow.

### Generation 3 — distributed (Git, Mercurial — both 2005)

A **distributed VCS (DVCS)** abolishes the privileged server: *every clone is a full repository*, containing the complete history. Synchronization becomes an explicit, peer-to-peer exchange of commits (`fetch`, `push`) between *equal* repositories.

```mermaid
flowchart TB
    H[("Shared hub repo<br/>(GitHub / Forgejo)<br/>full history")]
    A[("Alice's clone<br/>full history")]
    B[("Bob's clone<br/>full history")]
    C[("Carol's clone<br/>full history")]
    A <-->|"push / fetch"| H
    B <-->|"push / fetch"| H
    C <-->|"push / fetch"| H
    A <-.->|"could exchange directly"| B
```

Note the crucial subtlety: teams still *usually* designate one repository as the shared hub (that's what GitHub and your Forgejo are). But that's **convention, not architecture**. The hub holds nothing the clones don't; if it vanished, any clone could seed a new one. The consequences:

- **Everything local is instant.** History, diffs, branching, committing — all operations on your own disk. Work on a plane; sync later.
- **Inherent redundancy.** Every developer's laptop is a full backup of the project's history.
- **Branching becomes the workflow** rather than the emergency. Because branches are local and merges are first-class (Module 05), workflows like pull requests (Module 07) became possible.

The trigger for Git's birth is good lore: the Linux kernel had used a proprietary DVCS, BitKeeper, whose free licensing was revoked in April 2005. Linus Torvalds wrote the first version of Git in about two weeks, with explicit design goals: speed, strong integrity guarantees, full distribution, and the ability to handle a project the size of the kernel. Mercurial was born the same month from the same trigger; it's a fine system, but network effects (and GitHub) made Git the overwhelming standard — which is why this course is Git-focused.


[↑ Table of Contents](#table-of-contents)

## 3. Deltas vs snapshots — the storage insight

Most pre-Git systems think of history as **a chain of deltas**: store the original file, then store each change as a diff. To get revision 100, apply 99 patches.

Git flips this: conceptually, **every commit is a complete snapshot of the entire project tree**. When you commit, Git records what *all* files look like at that moment. Files that didn't change aren't copied — the snapshot simply *points at the identical content it already stored*.

```mermaid
flowchart LR
    subgraph "Delta-based (CVS, SVN)"
        D0["base file"] --> D1["Δ1"] --> D2["Δ2"] --> D3["Δ3"]
    end
    subgraph "Snapshot-based (Git)"
        S1["snapshot A<br/>(all files)"] --> S2["snapshot B<br/>(unchanged files reuse<br/>A's stored content)"] --> S3["snapshot C"]
    end
```

What makes that affordable is **content addressing**: every piece of content Git stores is named by the SHA-1 hash *of that content*. Two identical files — or the same file across a thousand commits — are stored exactly once, because they hash to the same name. (Git *does* use deltas, but only as a transparent compression detail inside packfiles — Module 17 dissects this.)

Content addressing buys a second, underrated property: **integrity**. Every object's name is its checksum, and commits include the hash of their tree and of their parent commits. Change one byte anywhere in history and every subsequent identifier changes. Corruption — accidental or malicious — cannot hide. This hash-chaining is also exactly why "rewriting history" (Module 09) creates *new* commits rather than editing old ones.


[↑ Table of Contents](#table-of-contents)

## 4. So what is a "repository", precisely?

Vocabulary you'll use every day from now on:

| Term | Meaning |
|------|---------|
| **Repository (repo)** | The database of snapshots + metadata. In Git, the hidden `.git/` directory. |
| **Working tree** | The ordinary files you see and edit — *a checkout of one snapshot*, plus your edits. |
| **Commit (noun)** | One recorded snapshot with author, date, message, and parent pointer(s). |
| **Branch** | A movable pointer to a commit; a named line of development. |
| **Clone** | A full copy of a repository, history included. |
| **Remote** | Another repository (usually on a forge) your repo knows how to exchange commits with. |
| **Forge** | A web platform around hosted repos: GitHub, Forgejo, GitLab… adds accounts, browsing, PRs, issues, CI. |

The forge distinction deserves repeating, because the lab will make you *feel* it: when you push the same repository to both GitHub and your Forgejo, the Git parts are byte-for-byte identical. Pull requests, issues, stars, Actions — those live in the forge's own database, *outside* Git. Your Forgejo instance proves it: tear it down with `--volumes` and the forge data is gone, but every clone still holds the entire Git history.


[↑ Table of Contents](#table-of-contents)

## 5. What version control is *not*

Calibrate expectations before the hands-on modules:

- **Not a backup system.** It versions what you *commit*. Uncommitted work is as fragile as ever (though Module 04's reflog softens even that). And a repo on one disk is one disk failure away from gone — that's what remotes are for.
- **Not for every kind of file.** Git excels at text. Large binaries (video, datasets, design files) bloat history because every version is stored forever — Module 15 introduces Git LFS for exactly this.
- **Not a deployment tool, not a project manager.** Those are layers built *on top* (CI/CD — Module 13; forge issue trackers).
- **Not magic merge resolution.** Git merges text mechanically and asks a human when changes overlap (Modules 05 and 10 make you good at that conversation).


[↑ Table of Contents](#table-of-contents)

## Summary

- Version control is a database of annotated snapshots: it answers *what changed, who changed it, why, and when*, and makes parallel work mergeable.
- Three generations: local (RCS), centralized (CVS/SVN — one server holds history), distributed (Git/Mercurial — every clone holds history).
- Git stores **snapshots, content-addressed by hash**, not file deltas; this gives deduplication, speed, and tamper-evident integrity.
- Hubs like GitHub or your Forgejo are *conventionally* central, not architecturally — they're forges layered on Git.
- Git is not a backup, binary-asset, or deployment system; the course covers the right tool for each of those edges later.

**Next:** the [Module 01 lab](01-why-version-control-lab.md) lets you feel the "before times" pain, then explore real history on both platforms — including mirroring a GitHub repo into your own forge.

[← Previous](00-course-setup.md) · [Next module: Git Fundamentals →](02-git-fundamentals.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
