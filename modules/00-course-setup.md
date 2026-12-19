# Module 00 — Course Setup & Lab Environment

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Course home](../README.md) · [Lab for this module](00-course-setup-lab.md) · [Next module →](01-why-version-control.md)

> **Level:** Beginner · **Theory time:** ~30 min · **Lab time:** ~45 min

This module gets your machine ready for the entire course. By the end you will have a working Git installation with a sane configuration, a GitHub account reachable over SSH, and — the special ingredient of this course — your **own private Git forge** running locally in a container. Every later module assumes this environment exists, so don't skip the lab.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. Why two platforms?](#1-why-two-platforms)
- [2. The lab environment, piece by piece](#2-the-lab-environment-piece-by-piece)
  - [The pieces](#the-pieces)
  - [Port allocation](#port-allocation)
  - [The management scripts](#the-management-scripts)
- [3. Configuring Git itself](#3-configuring-git-itself)
- [4. SSH keys — your authentication backbone](#4-ssh-keys--your-authentication-backbone)
- [5. First contact with Forgejo](#5-first-contact-with-forgejo)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Explain what each piece of the lab environment is and why the course uses it.
2. Install, start, stop, and tear down the local Forgejo forge with the provided scripts.
3. Configure Git's identity, default branch, and editor correctly.
4. Generate an SSH key and register it with both GitHub and Forgejo.
5. Verify the whole setup end to end.


[↑ Back to TOC](#table-of-contents)

---

## 1. Why two platforms?

Almost every Git tutorial points you at GitHub and stops there. That works, but it quietly teaches a misconception: that GitHub *is* Git. It isn't. Git is a distributed version control system that works entirely on your machine; GitHub, GitLab, Bitbucket, Codeberg, and Forgejo are *forges* — web applications wrapped around hosted Git repositories, adding accounts, browsing, pull requests, issues, and CI.

This course makes you do every lab **twice**, once against each kind of platform:

- **Track A — GitHub.** The platform you will almost certainly use professionally. Its workflows (forks, pull requests, Actions) are industry vocabulary.
- **Track B — Forgejo, self-hosted, local.** A complete forge running on *your* machine in a container. You are its administrator. Server-side topics that GitHub hides from you — server hooks, runner registration, instance configuration — become visible and hackable. And when you do something catastrophic (you will, on purpose, in Module 09), you can wipe it and start fresh in under a minute.

Doing the same operation on both platforms is the fastest way to internalize what is *Git* (identical everywhere) versus what is *platform* (different UI, same ideas).

> 💡 Forgejo is a community fork of Gitea, itself descended from Gogs. It powers [Codeberg](https://codeberg.org). If you ever use Gitea or GitLab, you'll find the concepts map one-to-one.


[↑ Back to TOC](#table-of-contents)

## 2. The lab environment, piece by piece

```mermaid
flowchart LR
    subgraph "Your machine"
        G["git CLI on the host"]
        subgraph "course-git-pod (rootless Podman)"
            F["Forgejo container<br/>web :1920, ssh :1921"]
            R["Actions runner container<br/>(optional: install.sh --with-runner, Module 13)"]
        end
        D[("named volume<br/>course-git-forgejo-data")]
        F --- D
    end
    GH["GitHub (cloud)"]
    G -->|"Track A"| GH
    G -->|"Track B http://localhost:1920 (127.0.0.1 only)"| F
```

### The pieces

- **Git on the host.** The only version-control tool you need installed. Everything server-side lives in containers.
- **Podman, rootless.** Podman runs containers without a daemon and without root. The forge runs entirely under your user account — a security posture worth getting used to.
- **A pod.** The course containers live inside one Podman *pod* named `course-git-pod`. A pod groups containers and owns their published ports, much like a Kubernetes pod. The Forgejo container is always installed; the Actions runner container is added only when you run `scripts/install.sh --with-runner` (you need it from Module 13).
- **Quadlet + systemd.** Instead of remembering long `podman run` commands, the course ships *Quadlet* unit files — small INI files that systemd turns into proper user services. `systemctl --user start course-git-pod-pod` and the forge is up; it can even auto-start at login.
- **Named volumes.** All of Forgejo's state — its SQLite database, your repositories, uploaded avatars — lives in the named volume `course-git-forgejo-data`. Containers are disposable; the volume is the data. Stop, rebuild, or upgrade containers freely: your repos survive. (There are deliberately **no bind mounts**; volumes are managed by Podman and never tangle with your filesystem layout.)
- **A repo-local `.env` file.** Every knob — ports, image tags, Forgejo settings — lives in `<course>/.env`, which `install.sh` creates from the committed `.env.example`. After install, make your changes in `.env` (never in `.env.example`). One file to inspect, one file to edit.

### Port allocation

This project owns host ports **1920–1929**. They are published on `127.0.0.1` only, so the forge is reachable from your machine (`http://localhost:1920`) but not from the rest of your network:

| Port | Service |
|------|---------|
| `1920` | Forgejo web UI and git-over-HTTP |
| `1921` | Forgejo git-over-SSH |
| `1922–1929` | reserved for future course services |

### The management scripts

Seven scripts in [`scripts/`](../scripts/) cover the whole lifecycle. Each is documented exhaustively — every option, example, and failure mode — in [`scripts/README.md`](../scripts/README.md). The short version:

| Script | One-liner |
|--------|-----------|
| `install.sh` | First-time setup: units, volumes, images, `.env`. |
| `build.sh` | Refresh images, validate unit files. |
| `rebuild.sh` | Apply `.env`/unit changes: build + re-render + restart. |
| `start.sh` | Start the pod, wait until the forge answers. |
| `stop.sh` | Stop the pod. Data persists. |
| `restart.sh` | Stop + start. |
| `uninstall.sh` | Remove containers, pod and images; keeps the data volume and unit files unless you add `--purge` (deletes the data ⚠️) and/or `--remove-quadlets`. |

The lifecycle as a state machine:

```mermaid
stateDiagram-v2
    [*] --> Installed: install.sh
    Installed --> Running: start.sh
    Running --> Installed: stop.sh
    Running --> Running: restart.sh / rebuild.sh
    Installed --> [*]: uninstall.sh (data kept)
    Running --> [*]: uninstall.sh --purge (data destroyed)
```


[↑ Back to TOC](#table-of-contents)

## 3. Configuring Git itself

Git records *who* made every commit, and it takes that answer from configuration. If no identity is configured, Git either refuses to commit or — depending on your system — silently guesses one such as `you@hostname`, which then ends up in your history forever. Set it explicitly. Git configuration lives at three levels, each overriding the previous:

| Level | File | Flag | Scope |
|-------|------|------|-------|
| system | `/etc/gitconfig` | `--system` | every user on the machine |
| global | `~/.gitconfig` | `--global` | every repo of *your* user |
| local | `<repo>/.git/config` | `--local` (default) | one repository |

The three settings everyone must make, exactly once, globally:

```bash
git config --global user.name  "Ada Lovelace"
git config --global user.email "ada@example.com"
git config --global init.defaultBranch main
```

A few more the course recommends:

```bash
git config --global core.editor "nano"        # or vim, code --wait, etc.
git config --global pull.rebase true           # how `git pull` reconciles diverged branches; explained in Module 06
git config --global color.ui auto
```

Inspect everything, including where each value comes from:

```bash
git config --list --show-origin
```

> 💡 The email you configure should match an email registered on GitHub/Forgejo — that's how the platforms link commits to your profile. GitHub offers a `…@users.noreply.github.com` address if you prefer privacy; we cover identity and signing properly in Module 16.


[↑ Back to TOC](#table-of-contents)

## 4. SSH keys — your authentication backbone

Both platforms accept two transport protocols for pushing and pulling:

- **HTTPS** — URL looks like `https://github.com/you/repo.git`; authenticates with tokens. Easy through firewalls, annoying token management.
- **SSH** — URL looks like `git@github.com:you/repo.git`; authenticates with a keypair. Configure once, never type a password again.

This course standardizes on **SSH**. You'll generate one modern Ed25519 keypair and register the *public* half with both platforms:

```bash
ssh-keygen -t ed25519 -C "git-course"
```

This creates `~/.ssh/id_ed25519` (private — never leaves your machine, never gets pasted anywhere) and `~/.ssh/id_ed25519.pub` (public — paste freely into forge settings).

The local Forgejo listens for SSH on port **1921** rather than the default 22, so the lab also adds a snippet to `~/.ssh/config` to make that seamless:

```
Host forgejo-local
    HostName localhost
    Port 1921
    User git
    IdentityFile ~/.ssh/id_ed25519
```

After that, `git clone forgejo-local:you/repo.git` just works.

```mermaid
sequenceDiagram
    participant You as "git push"
    participant SSH as "ssh client"
    participant Forge as "GitHub / Forgejo"
    You->>SSH: connect as user git
    SSH->>Forge: prove possession of private key
    Forge->>Forge: match against your registered public key
    Forge-->>SSH: authenticated as <you>
    SSH-->>You: encrypted channel, push proceeds
```


[↑ Back to TOC](#table-of-contents)

## 5. First contact with Forgejo

The lab walks you through the forge's first-run experience. Two things to understand before you click:

1. **The first registered account matters.** With this course's configuration, registration is open and the *first* user you create becomes an administrator. You'll create one admin account (suggested name: `coursemaster`) and later, in collaboration modules, additional plain accounts to simulate teammates — something you cannot easily do on GitHub.
2. **`ROOT_URL` and clone URLs.** Forgejo advertises clone URLs based on its configuration (`http://localhost:1920/...`, SSH port 1921). The ports come from `FORGEJO_HTTP_PORT`/`FORGEJO_SSH_PORT` in your `.env` (copied from `.env.example` by `install.sh`); the Forgejo unit derives `ROOT_URL` and Forgejo's own listen port from them, so they always match. To change ports, edit `.env` (not `.env.example`) and run `rebuild.sh`.


[↑ Back to TOC](#table-of-contents)

## Summary

- Git is the tool; GitHub and Forgejo are *forges* hosting Git repositories. The course uses both so you learn the difference.
- Your lab forge runs rootless in a Podman pod, managed by systemd via Quadlet units, with all state on a named volume and all configuration in a repo-local `.env`. Host ports 1920 (HTTP) and 1921 (SSH).
- `scripts/` contains the full lifecycle: install → start → stop/restart/rebuild → uninstall. Details in `scripts/README.md`.
- Git needs `user.name`, `user.email`, and (recommended) `init.defaultBranch main` configured globally before the first commit.
- One Ed25519 SSH key, registered on both platforms, authenticates everything for the rest of the course.

**Now do the [Module 00 lab](00-course-setup-lab.md)** — it sets all of this up for real and verifies every piece.

[← Course home](../README.md) · [Next module: Why Version Control? →](01-why-version-control.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
