# Lab Environment Scripts

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

These scripts manage the course's local Git forge — a [Forgejo](https://forgejo.org) instance (plus an optional Forgejo Actions runner for Module 13) running **rootless under Podman**, supervised by **systemd user services** generated from the Quadlet templates in [`../quadlet/`](../quadlet/).

## Table of Contents

- [Architecture at a glance](#architecture-at-a-glance)
- [Script reference](#script-reference)
- [Common workflows](#common-workflows)
- [Troubleshooting](#troubleshooting)

## Architecture at a glance

```mermaid
flowchart TB
    ENVEX[".env.example<br/>(committed template)"] -->|"copied once by install.sh"| ENV[".env<br/>(repo-local, gitignored)"]
    TPL["quadlet/*.pod, *.container<br/>(templates with @TOKENS@)"] -->|"rendered by install.sh"| UNITS["~/.config/containers/systemd/<br/>installed units"]
    ENV -->|"port + image values"| UNITS
    UNITS -->|"systemd generator"| SVC["user services:<br/>course-git-pod-pod<br/>course-git-forgejo<br/>course-git-runner"]
    SVC --> POD["course-git-pod<br/>(rootless Podman pod)"]
    POD --> FJ["Forgejo container<br/>:1920 HTTP / :1921 SSH"]
    POD --> RN["Runner container<br/>(opt-in, Module 13)"]
    FJ --- V1[("course-git-forgejo-data")]
    RN --- V2[("course-git-runner-data")]
```

Key properties:

- **Rootless, no Docker.** Everything runs as your user via Podman. No daemon, no root.
- **Everything in a pod.** Both containers join `course-git-pod`; the pod owns the published ports.
- **Named volumes only — no bind mounts.** All forge state lives in `course-git-forgejo-data` (and `course-git-runner-data`). Stopping, rebuilding, even tearing down (without `--volumes`) never loses data.
- **Repo-local `.env`.** All configuration — ports, image tags, Forgejo settings — lives in `<repo>/.env` (created from `.env.example`). The installed units' `EnvironmentFile=` points back at it; no host-level env files.
- **Templates, not hand-edited units.** The files in `quadlet/` contain `@TOKENS@`; `install.sh`/`rebuild.sh` substitute values from `.env` and install the result into `~/.config/containers/systemd/`. Edit `.env` (or the templates), then run `rebuild.sh` — never edit the installed copies.
- **Port allocation.** This project owns host ports **1920–1929**: `1920` Forgejo HTTP, `1921` Forgejo SSH, the rest reserved.


[↑ Table of Contents](#table-of-contents)

## Script reference

All scripts are run from anywhere (`./scripts/<name>.sh`), exit non-zero on failure, support `-h`/`--help`, and share helpers from `lib.sh` (which is sourced, never executed).

---

### `install.sh` — first-time setup

Installs everything the stack needs. Safe to re-run at any time (idempotent): existing volumes and the existing `.env` are left untouched, unit files are re-rendered.

What it does, in order:

1. Verifies `podman` is installed and a systemd **user** session is available.
2. Creates `.env` from `.env.example` **only if `.env` does not exist**.
3. Renders the three Quadlet templates (substituting `@FORGEJO_HTTP_PORT@`, `@FORGEJO_SSH_PORT@`, `@FORGEJO_IMAGE@`, `@RUNNER_IMAGE@`, `@ENV_FILE@` from `.env`) into `~/.config/containers/systemd/` and runs `systemctl --user daemon-reload`.
4. Validates the units with the Quadlet generator's `-dryrun` mode (warns if the binary isn't found).
5. Creates the named volumes `course-git-forgejo-data` and `course-git-runner-data` if missing.
6. Pulls the Forgejo image (and the runner image with `--with-runner`).

| Option | Effect |
|--------|--------|
| `--with-runner` | Also pull the Forgejo Actions runner image. You can defer this until Module 13. |
| `--no-pull` | Skip all image pulls — install units and volumes only. Useful offline or when images are already present. |
| `--linger` | Run `loginctl enable-linger $USER` so the forge keeps running after you log out. Without lingering, user services stop at logout and resume at next login. |
| `-h`, `--help` | Usage text. |

Examples:

```bash
./scripts/install.sh                       # standard first-time setup
./scripts/install.sh --with-runner --linger  # everything incl. CI runner, survive logout
./scripts/install.sh --no-pull             # re-render units only (config changed)
```

Destructive? **No.** Never deletes anything.

---

### `build.sh` — refresh images & validate units

"Build" for this stack means *pull/refresh upstream images and validate the installed units* — nothing is built from a Containerfile (both images are official upstream releases pinned in `.env`).

What it does:

1. Confirms the units are installed (errors if not — run `install.sh` first).
2. Runs the Quadlet generator in `-dryrun` mode and **fails** if the units don't validate.
3. Pulls any image missing locally; with `--pull-always`, re-pulls even when the tag exists (to pick up upstream re-tags, e.g. a moved `:13`).

| Option | Effect |
|--------|--------|
| `--pull-always` | Always pull, even if an image with the same tag is present locally. |
| `--check-only` | Validate units only; never touch images. Good for CI-style sanity checks. |
| `-h`, `--help` | Usage text. |

Examples:

```bash
./scripts/build.sh                  # validate + pull anything missing
./scripts/build.sh --pull-always    # grab the newest upstream images
./scripts/build.sh --check-only     # just lint the quadlet units
```

Destructive? **No.** A pulled newer image is not used until the stack restarts (see `rebuild.sh`).

---

### `rebuild.sh` — build + apply

The "make my changes take effect" script. Use it after editing `.env`, after editing a Quadlet template, or to move to newer images.

What it does:

1. Runs `build.sh` (forwarding `--pull-always` if given).
2. Re-renders all Quadlet templates from `quadlet/` + current `.env` values and reinstalls them, then `daemon-reload`.
3. Restarts the pod via `restart.sh` (skipped with `--no-restart`), which brings containers back on the new images/config.

| Option | Effect |
|--------|--------|
| `--pull-always` | Forwarded to `build.sh`. |
| `--no-restart` | Prepare everything but don't bounce the running stack; apply later with `restart.sh`. |
| `-h`, `--help` | Usage text. |

Examples:

```bash
./scripts/rebuild.sh                       # apply .env/template changes now
./scripts/rebuild.sh --pull-always         # upgrade to newest images and restart
./scripts/rebuild.sh --no-restart          # stage changes; restart during a quiet moment
```

Destructive? **No data loss** — containers are recreated, named volumes persist. The forge is briefly unavailable during the restart.

---

### `start.sh` — start the stack

Starts the pod's systemd user service (`course-git-pod-pod.service` — Quadlet appends `-pod` to `.pod` unit names). The pod `Wants=` the Forgejo container service, so the forge comes up with it. The Actions runner is intentionally **not** auto-started (it must be registered first — Module 13): start it explicitly with `systemctl --user start course-git-runner`.

After starting, the script polls Forgejo's `/api/healthz` endpoint until it answers (default: up to 90 s) and then prints the web/SSH URLs.

| Option | Effect |
|--------|--------|
| `--no-wait` | Return immediately after requesting the start; skip the health poll. |
| `--timeout <seconds>` | How long to wait for the health endpoint (default `90`). |
| `-h`, `--help` | Usage text. |

Examples:

```bash
./scripts/start.sh                # start and wait until the forge answers
./scripts/start.sh --no-wait      # fire and forget
./scripts/start.sh --timeout 180  # slow disk / first boot with migrations
```

Exit code: non-zero if the units aren't installed or the health wait times out (the pod may still be starting — check `journalctl --user -u course-git-forgejo -e`).

---

### `stop.sh` — stop the stack

Stops the pod and every container in it (runner included, if running). **Nothing is removed.** All data stays in the named volumes; `start.sh` resumes exactly where you left off.

| Option | Effect |
|--------|--------|
| `--quiet` | Suppress the informational output (errors still print). Used internally by `restart.sh`. |
| `-h`, `--help` | Usage text. |

```bash
./scripts/stop.sh
```

Destructive? **No.**

---

### `restart.sh` — stop + start

Convenience wrapper: `stop.sh --quiet` followed by `start.sh` (health wait included). Accepts and forwards `start.sh`'s options.

| Option | Effect |
|--------|--------|
| `--no-wait` | Forwarded to `start.sh`. |
| `--timeout <seconds>` | Forwarded to `start.sh`. |
| `-h`, `--help` | Usage text. |

```bash
./scripts/restart.sh
./scripts/restart.sh --timeout 180
```

Destructive? **No.**

---

### `teardown.sh` — full teardown

Removes the stack from your machine. **By default your data survives**: only the systemd units, pod, and containers are removed; named volumes and images stay, so `install.sh` + `start.sh` later restores the forge with every repository intact.

What it does, in order:

1. Stops the pod and the runner service.
2. Deletes the installed unit files from `~/.config/containers/systemd/` and reloads the user daemon.
3. Force-removes any leftover containers and the pod definition.
4. With `--volumes`: deletes the named volumes — **this permanently destroys every repository, user account, and setting on your local forge.** You get an interactive confirmation prompt unless `--yes` is passed.
5. With `--images`: removes the pulled Forgejo/runner images.

| Option | Effect |
|--------|--------|
| `--volumes` | ⚠️ Also delete named volumes (all forge data). Prompts for confirmation. |
| `--images` | Also remove the pulled container images. |
| `--all` | Shorthand for `--volumes --images`. |
| `--yes` | Answer "yes" to every confirmation prompt (for scripting). ⚠️ Combine with `--volumes` only when you really mean it. |
| `-h`, `--help` | Usage text. |

Examples:

```bash
./scripts/teardown.sh                  # remove services; KEEP all data and images
./scripts/teardown.sh --volumes        # remove everything incl. data (asks first)
./scripts/teardown.sh --all --yes      # scorched earth, no questions (scripted)
```

| Variant | Units | Pod/containers | Volumes (data) | Images |
|---------|:-----:|:--------------:|:--------------:|:------:|
| default | removed | removed | **kept** | kept |
| `--volumes` | removed | removed | **deleted** ⚠️ | kept |
| `--images` | removed | removed | kept | removed |
| `--all` | removed | removed | **deleted** ⚠️ | removed |

---

### `lib.sh` — shared helpers (not a command)

Sourced by every script; running it directly does nothing useful. Provides: path constants, colored logging (`info`/`ok`/`warn`/`die`), the `confirm` prompt (honoring `--yes` via `ASSUME_YES`), `.env` loading with defaults, Quadlet template rendering (`render_unit`), generator discovery (`quadlet_bin`), and the Forgejo health-wait loop.


[↑ Table of Contents](#table-of-contents)

## Common workflows

| I want to… | Run |
|------------|-----|
| Set up the lab for the first time | `./scripts/install.sh && ./scripts/start.sh` |
| Pause the lab (keep everything) | `./scripts/stop.sh` |
| Resume the lab | `./scripts/start.sh` |
| Change a port / setting in `.env` | edit `.env`, then `./scripts/rebuild.sh` |
| Upgrade Forgejo to a newer image | bump tag in `.env` (or keep tag) → `./scripts/rebuild.sh --pull-always` |
| Set up the CI runner (Module 13) | `./scripts/install.sh --with-runner`, then follow the Module 13 lab |
| Remove the lab but keep my repos | `./scripts/teardown.sh` |
| Remove absolutely everything | `./scripts/teardown.sh --all` |
| Watch forge logs | `journalctl --user -u course-git-forgejo -f` |
| Check service status | `systemctl --user status course-git-pod-pod course-git-forgejo` |


[↑ Table of Contents](#table-of-contents)

## Troubleshooting

- **`start.sh` says units aren't installed** → run `./scripts/install.sh`.
- **Health wait times out on first boot** → first start runs DB migrations; try `./scripts/start.sh --timeout 180` and watch `journalctl --user -u course-git-forgejo -f`.
- **Port already in use** → something else grabbed 1920/1921. Either stop it or change `FORGEJO_HTTP_PORT`/`FORGEJO_SSH_PORT` in `.env` (stay inside 1920–1929) and `./scripts/rebuild.sh`.
- **Forge gone after reboot/logout** → user services stop at logout without lingering: `./scripts/install.sh --linger`.
- **`systemctl --user` errors about no bus/session** → you're probably root or in a `sudo su` shell; use your regular user login.

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
