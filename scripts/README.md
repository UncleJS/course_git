# Lab Environment Scripts

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

These scripts manage the course's local Git forge — a [Forgejo](https://forgejo.org) instance (plus an optional Forgejo Actions runner for Module 13) running **rootless under Podman**, supervised by **systemd user services** generated from the Quadlet templates in [`../quadlet/`](../quadlet/).

## Table of Contents

- [Architecture at a glance](#architecture-at-a-glance)
- [Script reference](#script-reference)
  - [`install.sh` — first-time setup](#installsh--first-time-setup)
  - [`build.sh` — validate units, refresh and build images](#buildsh--validate-units-refresh-and-build-images)
  - [`rebuild.sh` — build + apply](#rebuildsh--build--apply)
  - [`start.sh` — start the stack](#startsh--start-the-stack)
  - [`stop.sh` — stop the stack](#stopsh--stop-the-stack)
  - [`restart.sh` — stop + start](#restartsh--stop--start)
  - [`uninstall.sh` — remove the lab](#uninstallsh--remove-the-lab)
  - [`common.sh` — shared names and helpers (not a command)](#commonsh--shared-names-and-helpers-not-a-command)
- [Common workflows](#common-workflows)
- [Troubleshooting](#troubleshooting)

## Architecture at a glance

```mermaid
flowchart TB
    ENVEX[".env.example<br/>(committed template)"] -->|"copied once by install.sh<br/>(+ random SECRET_KEY)"| ENV[".env<br/>(repo-local, gitignored)"]
    TPL["quadlet/*.pod, *.container,<br/>*.volume, *.build<br/>(templates with @TOKENS@)"] -->|"rendered + validated<br/>by install.sh / rebuild.sh"| UNITS["~/.config/containers/systemd/<br/>installed units"]
    ENV -->|"port + image values"| UNITS
    CF["containers/runner/Containerfile"] -->|"course-git-runner.build"| IMG["localhost/course-git-runner"]
    UNITS -->|"systemd generator"| SVC["user services:<br/>course-git-pod-pod<br/>course-git-forgejo<br/>course-git-runner (opt-in)"]
    SVC --> POD["course-git-pod<br/>(rootless Podman pod)<br/>127.0.0.1:1920 HTTP / 127.0.0.1:1921 SSH"]
    POD --> FJ["Forgejo container<br/>listens on :1920 inside the pod too"]
    POD --> RN["Runner container<br/>(opt-in, Module 13)"]
    IMG --> RN
    FJ --- V1[("course-git-forgejo-data<br/>(.volume unit)")]
    RN --- V2[("course-git-runner-data<br/>(.volume unit)")]
```

Key properties:

- **Rootless, no Docker.** Everything runs as your user via Podman (≥ 5.0). No daemon, no root, no `sudo`.
- **Everything in a pod.** Both containers join `course-git-pod`; the pod owns the published ports.
- **Local only.** Both ports are published on `127.0.0.1`, so the forge is reachable from this machine but not from your network.
- **Same port inside and out.** Forgejo listens on `FORGEJO_HTTP_PORT` (1920) inside the pod as well, so its `ROOT_URL` (`http://localhost:1920/`) works from your browser *and* from CI jobs in the runner container. The Forgejo unit derives `ROOT_URL`, `HTTP_PORT` and `SSH_PORT` from the port values in `.env`, so they cannot drift apart.
- **Named volumes only — no bind mounts.** All forge state lives in `course-git-forgejo-data` (and `course-git-runner-data`), each defined as a Quadlet `.volume` unit; systemd creates them on first start. Stopping, rebuilding, even uninstalling (without `--purge`) never loses data.
- **Repo-local `.env`.** All configuration — ports, image tags, Forgejo settings — lives in `<repo>/.env` (created from `.env.example`). The Forgejo unit's `EnvironmentFile=` points back at it; no host-level env files. The runner deliberately does *not* get `.env`, so CI jobs can't read Forgejo's secret key.
- **A custom runner image.** The upstream runner image lacks Node.js and curl, which `actions/checkout` and the Module 13 release step need. `containers/runner/Containerfile` adds `nodejs`, `curl`, `git` and `bash`; the Quadlet `.build` unit (and `build.sh`) builds it as `localhost/course-git-runner:latest`.
- **Templates, not hand-edited units.** The files in `quadlet/` contain `@TOKENS@`; `install.sh`/`rebuild.sh` substitute values from `.env`, validate the result with the Quadlet generator, and install it into `~/.config/containers/systemd/`. Edit `.env` (or the templates), then run `rebuild.sh` — never edit the installed copies.
- **Labelled.** Everything the lab creates is named `course-git-*` and labelled `io.unclejs.project=course-git`, so `uninstall.sh` can find all of it.
- **Records what it added.** The scripts keep a small, gitignored `.state/` folder in the repo: `.state/images` lists the images the lab pulled or built (never images that were already on your machine; `start.sh` adds images systemd is about to fetch), a marker notes whether `install.sh --linger` turned lingering on, and another whether the first install found no `localhost/podman-pause` pod infra image (so the lab created it). `uninstall.sh` removes only what these records name. Records stay until a full uninstall, so images systemd pulls again later are still known. When `.state/` is first created over a lab installed by an older course version, the current Forgejo and runner images are recorded as the lab's.
- **Plain repo path.** The repo path ends up in the unit files, so the scripts refuse to run from a path containing a space, `%`, `"` or `\`.
- **Port allocation.** This project owns host ports **1920–1929**: `1920` Forgejo HTTP, `1921` Forgejo SSH, the rest reserved.


[↑ Back to TOC](#table-of-contents)

## Script reference

All scripts can be run from anywhere (`./scripts/<name>.sh`; they `cd` to the repo root themselves), use `set -euo pipefail`, exit non-zero on failure, support `-h`/`--help`, and share names and helpers from `common.sh` (which is sourced, not run). They only call `podman` and `systemctl --user` (plus `curl` for the health wait); everything else happens in containers.

---

### `install.sh` — first-time setup

Installs everything the stack needs. Safe to re-run at any time (idempotent): the existing `.env` and volumes are left untouched, unit files are re-rendered.

What it does, in order:

1. Checks the prerequisites: rootless `podman` **≥ 5.0** and a systemd **user** session (`systemctl --user show-environment`). Warns if `curl` is missing on the host.
2. Creates `.env` from `.env.example` **only if `.env` does not exist**. For a brand-new forge (no `course-git-forgejo-data` volume yet) it appends a random `FORGEJO__security__SECRET_KEY`. It also adds `FORGEJO__server__LFS_START_SERVER=true` to an older `.env` that lacks it (Git LFS, Module 15).
3. Renders the Quadlet templates (substituting `@FORGEJO_HTTP_PORT@`, `@FORGEJO_SSH_PORT@`, `@FORGEJO_IMAGE@`, `@RUNNER_IMAGE@`, `@ENV_FILE@`, `@REPO_ROOT@` from `.env`) into a temporary folder and validates them with the Quadlet generator's `-dryrun` mode, looking at the course-git units only. **If validation fails, the install stops and nothing is installed.**
4. Copies the validated units into `~/.config/containers/systemd/` and runs `systemctl --user daemon-reload`. The core units are the pod, the Forgejo container and its `.volume`; the runner's container, `.volume` and `.build` units are added with `--with-runner` (and kept up to date on later runs once installed — the installed `course-git-runner.build` is the marker). An older course version installed `course-git-runner.container` on every install; without `--with-runner` that leftover unit is stopped and removed.
5. Pulls the Forgejo image, unless it is already present.
6. With `--with-runner`: pulls the runner base image (if missing) and builds `localhost/course-git-runner:latest`.
7. Records every image it pulled or built (or, with `--no-pull`, that systemd will fetch on first start) in `.state/images`.

| Option | Effect |
|--------|--------|
| `--with-runner` | Also install the Forgejo Actions runner units and build the runner image. You can defer this until Module 13. |
| `--no-pull` | Skip all image pulls and the runner build — install units only. Missing images are pulled/built when the services first start. |
| `--linger` | Run `loginctl enable-linger "$(id -un)"` so the forge keeps running after you log out. Without lingering, user services stop at logout and resume at next login. If lingering was off, a marker in `.state/` lets `uninstall.sh --remove-quadlets` turn it off again; if it was already on, it is left alone. |
| `-h`, `--help` | Usage text. |

Examples:

```bash
./scripts/install.sh                         # standard first-time setup
./scripts/install.sh --with-runner --linger  # everything incl. CI runner, survive logout
./scripts/install.sh --no-pull               # re-render units only (config changed)
```

Destructive? **No.** Never deletes data. The only thing it removes is an old-style runner unit from an earlier course version (see step 4).

---

### `build.sh` — validate units, refresh and build images

"Build" for this stack means *validate the installed units, pull/refresh the upstream images, and build the course runner image*. The new images are used once the stack restarts.

What it does:

1. Confirms the units are installed (errors if not — run `install.sh` first).
2. Runs the Quadlet generator in `-dryrun` mode on the installed course-git units and **fails** if they don't validate.
3. Pulls the Forgejo image if it is missing; with `--pull-always`, re-pulls even when the tag exists (to pick up upstream re-tags, e.g. a moved `:13`).
4. If the runner is installed: pulls its base image the same way and builds `localhost/course-git-runner:latest` from `containers/runner/Containerfile`, with the same tag, labels and base image as `quadlet/course-git-runner.build`.

| Option | Effect |
|--------|--------|
| `--pull-always` | Always pull, even if an image with the same tag is present locally; the runner build re-pulls its base image too. |
| `--check-only` | Validate units only; never touch images. Good for CI-style sanity checks. |
| `-h`, `--help` | Usage text. |

Examples:

```bash
./scripts/build.sh                  # validate + pull anything missing + build the runner image
./scripts/build.sh --pull-always    # grab the newest upstream images
./scripts/build.sh --check-only     # just lint the quadlet units
```

Destructive? **No.** A newer image is not used until the stack restarts (see `rebuild.sh`).

---

### `rebuild.sh` — build + apply

The "make my changes take effect" script. Use it after editing `.env`, after editing a Quadlet template or the runner `Containerfile`, or to move to newer images.

What it does:

1. Re-renders the installed Quadlet templates from `quadlet/` + current `.env` values, validates them, reinstalls them and runs `daemon-reload` (the runner units only if the runner is installed).
2. Runs `build.sh` (forwarding `--pull-always` if given).
3. Restarts the pod via `restart.sh` (skipped with `--no-restart`), which brings containers back on the new images/config. If the runner was running, it is started again.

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

Starts the pod's systemd user service (`course-git-pod-pod.service` — Quadlet appends `-pod` to `.pod` unit names). Quadlet makes the pod want the Forgejo container service, so the forge comes up with it. The Actions runner is intentionally **not** auto-started (it must be registered first — Module 13): start it explicitly with `systemctl --user start course-git-runner`.

After starting, the script polls Forgejo's `/api/healthz` endpoint on `127.0.0.1` with host `curl` until it answers (default: up to 90 s) and then prints the web/SSH URLs.

| Option | Effect |
|--------|--------|
| `--no-wait` | Return immediately after requesting the start; skip the health poll (and the need for host `curl`). |
| `--timeout <seconds>` | How long to wait for the health endpoint (default `90`; must be a whole number). |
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

Stops the runner (if running) and the pod with every container in it. **Nothing is removed.** All data stays in the named volumes; `start.sh` resumes exactly where you left off. Works without `.env`, and does nothing (successfully) when the units aren't installed.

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

Convenience wrapper: `stop.sh --quiet` followed by `start.sh` (health wait included). Accepts and forwards `start.sh`'s options. If the Actions runner was running before, it is started again afterwards.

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

### `uninstall.sh` — remove the lab

Removes everything the lab needed to build and run. **By default your data and the Quadlet units survive**: named volumes and the installed units stay, so `start.sh` (or `install.sh` + `start.sh`) later brings the forge back with every repository intact. Works without `.env` (falls back to the default names and images).

What it does, in order:

1. Stops the runner, Forgejo, pod, image-build and volume services, and clears their failed state (`systemctl --user reset-failed`).
2. Removes the containers (including build containers left by an interrupted runner build) and the pod with its infra container.
3. Removes the built image `localhost/course-git-runner` and its intermediate/dangling layers (found by the `io.unclejs.project=course-git` label).
4. Removes the Forgejo and runner base images **the lab pulled** (listed in `.state/images`). It keeps, and reports, images that were already on the host before the install, and images another container or another Quadlet unit still uses (`Image=` in any `*.container`, `*.image`, `*.build` file, or `image:` in the YAML of a `*.kube` file, in `~/.config/containers/systemd/` and its subfolders, `$XDG_RUNTIME_DIR/containers/systemd/` or `/etc/containers/systemd/users/`). A kept image does not make the script fail; an image that could not be removed for any other reason is a leftover. Without `.state/images`, base images are removed only when there is evidence of a lab installed by an older course version (course-git units, volumes, containers or a pod); otherwise none are touched. A full uninstall (`--purge --remove-quadlets`) also removes the `localhost/podman-pause` pod infra image if the lab's install created it, unless another pod still uses it.
5. Removes any network or Podman secret named `course-git-*` (the lab normally creates none).
6. With `--purge`: deletes the named volumes — **this permanently destroys every repository, user account, and setting on your local forge, and the runner registration.** You get an interactive confirmation prompt unless `--yes` is passed.
7. With `--remove-quadlets`: deletes the repo's units from `~/.config/containers/systemd/` and runs `daemon-reload`.
8. Lingering: with `--remove-quadlets`, turns it off only if `install.sh --linger` turned it on (marker in `.state/`). Otherwise it just reports that lingering is on (turn it off yourself with `loginctl disable-linger "$(id -un)"` if nothing else needs it).
9. With both `--purge` and `--remove-quadlets`: deletes the repo-local `.state/` folder. Otherwise it is kept, so a later run still knows which images are the lab's.
10. **Checks for leftovers** — `podman ps -a --external`, `pod ls`, `images`, `volume ls`, `network ls`, `secret ls`, the unit folder and the systemd units, filtered to `course-git-*` names and the project label — reports anything that should be gone given the flags, and **exits non-zero** only if something remains. Images it kept on purpose (step 4) are reported but don't count.
11. Lists what it kept: only volumes, units and `.state/` that actually still exist.

| Option | Effect |
|--------|--------|
| `--purge` | ⚠️ Also delete the named volumes (all forge data). Prompts for confirmation. |
| `--remove-quadlets` | Also remove the installed Quadlet units and `daemon-reload`. |
| `-y`, `--yes` | Answer "yes" to every confirmation prompt (for scripting). ⚠️ Combine with `--purge` only when you really mean it. |
| `-h`, `--help` | Usage text. |

Examples:

```bash
./scripts/uninstall.sh                                    # remove containers/images; KEEP data and units
./scripts/uninstall.sh --purge                            # also delete all data (asks first)
./scripts/uninstall.sh --purge --remove-quadlets --yes    # remove everything, no questions (scripted)
```

| Variant | Containers, pod, images | Volumes (data) | Quadlet units |
|---------|:-----------------------:|:--------------:|:-------------:|
| default | removed | **kept** | kept |
| `--purge` | removed | **deleted** ⚠️ | kept |
| `--remove-quadlets` | removed | kept | removed |
| `--purge --remove-quadlets` | removed | **deleted** ⚠️ | removed |

`--purge --remove-quadlets` removes everything the lab added to Podman storage, systemd and `$HOME`, plus its `.state/` records; only the repo checkout (including its `.env`) remains. What it deliberately leaves: images that were on the host before the install or that something else still uses, and lingering if it was not turned on by `install.sh` — all reported. With the units kept, the pod would start again at your next login.

---

### `common.sh` — shared names and helpers (not a command)

Sourced by every script; running it directly only prints a short note. Holds the shared names (pod, services, containers, images, volumes, unit files, label, default ports and images) and the helpers: colored logging (`info`/`ok`/`warn`/`die`), the `confirm` prompt (honoring `--yes` via `ASSUME_YES`), prerequisite checks (podman ≥ 5.0, systemd user session), `.env` loading with defaults (tolerating CRLF line endings; `stop.sh`/`uninstall.sh` fall back to the default ports if `.env` is missing or broken), `.env` creation, the `.state/` records of pulled/built images, escaped Quadlet template rendering (`render_unit`), scoped `-dryrun` validation and unit installation, image pulls, the runner image build, and the Forgejo health-wait loop.


[↑ Back to TOC](#table-of-contents)

## Common workflows

| I want to… | Run |
|------------|-----|
| Set up the lab for the first time | `./scripts/install.sh && ./scripts/start.sh` |
| Pause the lab (keep everything) | `./scripts/stop.sh` |
| Resume the lab | `./scripts/start.sh` |
| Change a port / setting in `.env` | edit `.env`, then `./scripts/rebuild.sh` |
| Upgrade Forgejo to a newer image | bump tag in `.env` (or keep tag) → `./scripts/rebuild.sh --pull-always` |
| Set up the CI runner (Module 13) | `./scripts/install.sh --with-runner`, then follow the Module 13 lab |
| Start the registered runner | `systemctl --user start course-git-runner` |
| Remove the lab but keep my repos | `./scripts/uninstall.sh` |
| Remove absolutely everything | `./scripts/uninstall.sh --purge --remove-quadlets` |
| Watch forge logs | `journalctl --user -u course-git-forgejo -f` |
| Check service status | `systemctl --user status course-git-pod-pod course-git-forgejo` |


[↑ Back to TOC](#table-of-contents)

## Troubleshooting

- **`start.sh` says units aren't installed** → run `./scripts/install.sh`.
- **`install.sh` says Quadlet validation failed** → the generator's messages are printed above; usually a bad value in `.env` or an edited template. Nothing was installed.
- **"podman … is too old"** → the course needs podman ≥ 5.0 (Quadlet `.pod` and `.build` units).
- **Health wait times out on first boot** → first start runs DB migrations; try `./scripts/start.sh --timeout 180` and watch `journalctl --user -u course-git-forgejo -f`.
- **Port already in use** → something else grabbed 1920/1921. Either stop it or change `FORGEJO_HTTP_PORT`/`FORGEJO_SSH_PORT` in `.env` (stay inside 1920–1929) and `./scripts/rebuild.sh`. `ROOT_URL` and the in-pod port follow automatically.
- **Forge gone after reboot/logout** → user services stop at logout without lingering: `./scripts/install.sh --linger`.
- **`systemctl --user` errors about no bus/session** → you're probably root or in a `sudo su` shell; use your regular user login.
- **`uninstall.sh` exits non-zero** → something that should have been removed is still there; the script lists it under "Leftovers found". Check the listed item (e.g. a service that would not stop) and run `uninstall.sh` again.
- **`uninstall.sh` kept an image** → a warning (exit code 0) means another container or Quadlet unit still uses it, or it was on the host before the install. Nothing to do unless you want it gone; if you remove the other user, the next `uninstall.sh` run removes images the lab pulled.
- **Runner logs** → `podman logs course-git-runner` (or `journalctl --user -u course-git-runner`, where the user journal is available).
- **Runner registered against an old address** → `install.sh` and `rebuild.sh` read the runner's registration (`/data/.runner` in the `course-git-runner-data` volume, read-only via `podman unshare`) and warn if it points somewhere other than the current Forgejo URL — e.g. `http://localhost:3000` from an older course version. Register again:

  ```bash
  systemctl --user stop course-git-runner
  podman unshare rm "$(podman volume inspect --format '{{.Mountpoint}}' course-git-runner-data)/.runner"
  systemctl --user start course-git-runner      # waits for registration
  ```

  Then delete the old runner under Forgejo **Site Administration → Actions → Runners** and register with a new token as in the Module 13 lab (step 3: `--instance http://localhost:1920 --labels local:host`).

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
