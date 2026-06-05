# Version Control with Git — Beginner to Advanced

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

A complete, self-contained course that takes you from "what is version control?" to confidently rebasing, bisecting, signing, and reading Git's object database by hand. Every module pairs **extensive written theory** with a **hands-on lab**, and every lab runs on **two platforms in parallel**: **GitHub** (the world's largest Git host) and **Forgejo** (a lightweight, self-hosted Git forge running locally in a rootless Podman container). By the end you will not only know Git — you will understand *why* it behaves the way it does, and you will have operated both a cloud and a self-hosted collaboration platform.

---

## Table of Contents

- [Who this course is for](#who-this-course-is-for)
- [How the course works](#how-the-course-works)
- [Module map](#module-map)
- [The lab environment](#the-lab-environment)
- [Conventions used throughout](#conventions-used-throughout)
- [Suggested pace](#suggested-pace)

## Who this course is for

- **Complete beginners** who have never typed `git init`. Start at Module 00 and work forward — nothing is assumed beyond basic command-line comfort (`cd`, `ls`, editing a text file).
- **Day-to-day Git users** who clone, commit, and push but get nervous around `rebase`, detached HEADs, or merge conflicts. Skim Modules 02–06, then slow down from Module 07 onward.
- **Advanced users** who want the deep cuts: `rerere`, `bisect run`, server-side hooks, partial clones, packfile anatomy, and commit signing. Modules 09–17 are for you.

The course is **Git-focused**. Module 01 covers the broader history of version control (RCS, CVS, Subversion, the distributed revolution) so you understand the landscape, but every hands-on exercise uses Git.


[↑ Table of Contents](#table-of-contents)

## How the course works

Each module lives in the flat [`modules/`](modules/) folder as a **pair of files**:

| File | Contents |
|------|----------|
| `NN-topic.md` | The **theory**: extensive prose explanations, Mermaid diagrams, worked examples, and command walkthroughs. Read this first. |
| `NN-topic-lab.md` | The **lab**: step-by-step exercises with two tracks — **Track A: GitHub** and **Track B: Forgejo (local)** — plus a "Check your understanding" quiz at the end. |

You are strongly encouraged to do **both lab tracks**. Doing the same task on a cloud platform and on a self-hosted forge cements the insight that *Git is the protocol; the platforms are interchangeable*.

A complete command reference for everything taught in the course is in [`CHEATSHEET.md`](CHEATSHEET.md).

> **Lab working area:** labs create practice repositories under `~/git-course-labs/` on your machine — *not* inside this course folder — so your exercise repos never tangle with the course material itself.


[↑ Table of Contents](#table-of-contents)

## Module map

| # | Module | Theory | Lab | Level |
|---|--------|--------|-----|-------|
| 00 | Course Setup & Lab Environment | [theory](modules/00-course-setup.md) | [lab](modules/00-course-setup-lab.md) | Beginner |
| 01 | Why Version Control? | [theory](modules/01-why-version-control.md) | [lab](modules/01-why-version-control-lab.md) | Beginner |
| 02 | Git Fundamentals | [theory](modules/02-git-fundamentals.md) | [lab](modules/02-git-fundamentals-lab.md) | Beginner |
| 03 | Inspecting History | [theory](modules/03-inspecting-history.md) | [lab](modules/03-inspecting-history-lab.md) | Beginner |
| 04 | Undoing Things | [theory](modules/04-undoing-things.md) | [lab](modules/04-undoing-things-lab.md) | Beginner |
| 05 | Branching & Merging | [theory](modules/05-branching-merging.md) | [lab](modules/05-branching-merging-lab.md) | Beginner→Intermediate |
| 06 | Remotes & Synchronization | [theory](modules/06-remotes-synchronization.md) | [lab](modules/06-remotes-synchronization-lab.md) | Intermediate |
| 07 | Collaboration Workflows | [theory](modules/07-collaboration-workflows.md) | [lab](modules/07-collaboration-workflows-lab.md) | Intermediate |
| 08 | Tags & Releases | [theory](modules/08-tags-releases.md) | [lab](modules/08-tags-releases-lab.md) | Intermediate |
| 09 | Rewriting History | [theory](modules/09-rewriting-history.md) | [lab](modules/09-rewriting-history-lab.md) | Intermediate |
| 10 | Advanced Merging & Cherry-picking | [theory](modules/10-advanced-merging.md) | [lab](modules/10-advanced-merging-lab.md) | Intermediate→Advanced |
| 11 | Debugging with Git | [theory](modules/11-debugging-with-git.md) | [lab](modules/11-debugging-with-git-lab.md) | Advanced |
| 12 | Hooks & Automation | [theory](modules/12-hooks-automation.md) | [lab](modules/12-hooks-automation-lab.md) | Advanced |
| 13 | CI/CD with Git Platforms | [theory](modules/13-ci-cd-platforms.md) | [lab](modules/13-ci-cd-platforms-lab.md) | Advanced |
| 14 | Submodules, Subtrees & Monorepos | [theory](modules/14-submodules-monorepos.md) | [lab](modules/14-submodules-monorepos-lab.md) | Advanced |
| 15 | Large Files & Repo Maintenance | [theory](modules/15-large-files-maintenance.md) | [lab](modules/15-large-files-maintenance-lab.md) | Advanced |
| 16 | Signing & Security | [theory](modules/16-signing-security.md) | [lab](modules/16-signing-security-lab.md) | Advanced |
| 17 | Git Internals + Capstone | [theory](modules/17-git-internals-capstone.md) | [lab](modules/17-git-internals-capstone-lab.md) | Advanced |


[↑ Table of Contents](#table-of-contents)

## The lab environment

The course ships a **local Git forge** so you can practice server-side topics (pull requests, protected branches, server hooks, CI runners) without depending on — or polluting — your real accounts. The forge is [Forgejo](https://forgejo.org), running **rootless** under Podman, managed by **systemd user services** generated from Quadlet units, with all state on **named volumes** (no bind mounts).

```mermaid
flowchart LR
    subgraph "Your machine"
        G["git CLI<br/>(host)"]
        subgraph "course-git-pod (rootless Podman)"
            F["Forgejo<br/>HTTP :1920 / SSH :1921"]
            R["Forgejo Actions runner<br/>(optional, Module 13)"]
        end
        V1[("named volume<br/>course-git-forgejo-data")]
        V2[("named volume<br/>course-git-runner-data")]
        F --- V1
        R --- V2
    end
    GH["GitHub<br/>github.com"]
    G -->|"push / pull (Track A)"| GH
    G -->|"push / pull (Track B)<br/>http://localhost:1920"| F
    R -->|"polls for jobs"| F
```

**Port allocation:** this project owns host ports **1920–1929**. Forgejo's web UI is `http://localhost:1920`, its SSH endpoint is `localhost:1921`. The remaining ports are reserved for future course services.

### Quickstart

```bash
# 1. Install the Quadlet units, create volumes, pull images
./scripts/install.sh

# 2. Start the pod and wait for Forgejo to come up
./scripts/start.sh

# 3. Open the forge
xdg-open http://localhost:1920
```

Full lifecycle management (build, rebuild, stop, restart, full teardown) is covered in detail in [`scripts/README.md`](scripts/README.md). Module 00 walks you through setup step by step, including creating your Forgejo admin account and wiring up SSH keys for both platforms.

### Prerequisites

| Requirement | Why | Check with |
|-------------|-----|------------|
| `git` ≥ 2.40 | Everything | `git --version` |
| `podman` ≥ 4.4 (rootless) | Runs the Forgejo forge via Quadlet | `podman --version` |
| systemd user session | Manages the pod as user services | `systemctl --user is-system-running` |
| A GitHub account | Track A of every lab | [github.com/signup](https://github.com/signup) |
| A POSIX shell + text editor | Labs are command-line driven | — |

No other runtimes are required on the host. Everything server-side runs inside containers.


[↑ Table of Contents](#table-of-contents)

## Conventions used throughout

- **Track A / Track B** — every lab task is given for GitHub (Track A) and the local Forgejo (Track B). Commands that are identical for both are shown once.
- `$` prefixes a shell command you type; output follows without a prefix.
- Placeholders are written `<like-this>` — replace them, including the angle brackets.
- ⚠️ marks destructive or history-rewriting operations. Read those twice.
- 💡 marks tips and pro-level asides.
- Each theory module ends with a **Summary** and links to the matching lab; each lab ends with **Check your understanding** questions (answers at the bottom, no peeking).


[↑ Table of Contents](#table-of-contents)

## Suggested pace

| Profile | Pace |
|---------|------|
| Newcomer | 2 modules/week — ~9 weeks |
| Refresher | Modules 00–06 in one sitting, then 3/week |
| Advanced deep-dive | Modules 09–17 à la carte |

Start with [Module 00 — Course Setup](modules/00-course-setup.md).

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
