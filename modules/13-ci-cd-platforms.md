# Module 13 — CI/CD with Git Platforms

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](12-hooks-automation.md) · [Course home](../README.md) · [Lab](13-ci-cd-platforms-lab.md) · [Next →](14-submodules-monorepos.md)

> **Level:** Advanced · **Theory time:** ~60 min · **Lab time:** ~75 min

Continuous Integration is the practice that makes trunk-based development (Module 07) survivable and pull requests trustworthy: **every push triggers machines to build and test the change**, and the verdict gates the merge. This module covers the concepts and the two implementations you own: **GitHub Actions** and **Forgejo Actions** — deliberately near-identical in syntax, which lets you learn one YAML dialect and run it on both. The lab's special move: you'll *register and operate your own runner* — the machinery GitHub hides — as a container in your course pod.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. The shape of CI/CD](#1-the-shape-of-cicd)
- [2. The workflow dialect (one YAML, two platforms)](#2-the-workflow-dialect-one-yaml-two-platforms)
- [3. Runners — the machinery, demystified](#3-runners--the-machinery-demystified)
- [4. CI as a merge gate](#4-ci-as-a-merge-gate)
- [5. Tag-triggered releases — the Module 08 payoff](#5-tag-triggered-releases--the-module-08-payoff)
- [6. CI craft — the habits that keep pipelines likable](#6-ci-craft--the-habits-that-keep-pipelines-likable)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Explain the CI/CD pipeline: events → workflows → jobs → steps, and where runners fit.
2. Write a workflow YAML that triggers on push/PR, with jobs, steps, and actions.
3. Stand up and register a Forgejo Actions runner; explain labels and executor types.
4. Make CI a *merge gate* with required status checks on both platforms.
5. Build a tag-triggered release pipeline (Module 08's automation promise).
6. Know what belongs in CI versus hooks versus branch protection (the Module 12 stack, completed).


[↑ Back to TOC](#table-of-contents)

---

## 1. The shape of CI/CD

**CI (Continuous Integration):** integrate small changes often; let machines verify each one — build, test, lint — before it merges. The payoffs: bugs surface within minutes of being written (cheapest possible moment — and `bisect`-friendly, Module 11), `main` stays green, and "works on my machine" dies because the *reference machine* is the runner.

**CD (Continuous Delivery/Deployment):** extend the same pipeline to package and ship — every green merge produces a deployable artifact (delivery) or actually deploys (deployment).

The universal vocabulary, shared by GitHub Actions, Forgejo Actions, GitLab CI, and friends:

```mermaid
flowchart LR
    E["Event<br/>push (branch or tag) / PR / cron"] --> W["Workflow<br/>(a YAML file in the repo)"]
    W --> J1["Job: test<br/>(runs on a runner)"]
    W --> J2["Job: lint<br/>(parallel by default)"]
    J1 --> S1["Steps: checkout →<br/>setup → run tests"]
    J1 --> V{"verdict"}
    J2 --> V
    V -->|"green"| M["PR mergeable /<br/>artifact published"]
    V -->|"red"| X["merge blocked,<br/>author notified"]
```

- **Workflow** — a YAML file *committed to the repo* (`.github/workflows/` or `.forgejo/workflows/`). CI config is versioned, reviewed, and branch-specific like any code.
- **Event** — what triggers it: `push`, `pull_request`, `schedule`, `workflow_dispatch` (manual). There is no `tag` event: a pushed tag fires `push`, narrowed with a `tags:` filter (§5); `create` also fires when a branch or tag is created.
- **Job** — a set of steps on one runner; jobs run in parallel unless ordered with `needs:`.
- **Step** — a shell command (`run:`) or a reusable **action** (`uses:` — e.g. `actions/checkout`).
- **Runner** — the machine that executes jobs. GitHub provides hosted runners invisibly; on Forgejo *you* provide them — which is this module's teachable moment.


[↑ Back to TOC](#table-of-contents)

## 2. The workflow dialect (one YAML, two platforms)

Forgejo Actions deliberately implements GitHub Actions' syntax. One annotated example covers both:

```yaml
name: CI
on:
  push:
    branches: [main]
  pull_request:

jobs:
  test:
    runs-on: local                   # Forgejo: a runner LABEL (this course's runner: local). GitHub: ubuntu-latest
    steps:
      - uses: actions/checkout@v4    # fetch the repo into the job workspace
      - name: Run tests
        run: |
          ./run-tests.sh
      - name: Lint shell scripts
        run: bash -n scripts/*.sh

  build:
    needs: test                      # serialize: only after test passes
    runs-on: local
    steps:
      - uses: actions/checkout@v4
      - run: tar czf app.tar.gz src/
      - uses: actions/upload-artifact@v4
        with:
          name: app-bundle
          path: app.tar.gz
```

Platform deltas that actually matter:

| | GitHub Actions | Forgejo Actions |
|--|----------------|-----------------|
| Workflow dir | `.github/workflows/` | `.forgejo/workflows/` (falls back to `.github/workflows/`) |
| `runs-on` | hosted images (`ubuntu-latest`) or self-hosted labels | **your runner's labels** (e.g. `docker`, `local`) |
| Actions ecosystem | marketplace, `actions/*` | compatible; short names like `actions/checkout` resolve against `DEFAULT_ACTIONS_URL` (default `https://data.forgejo.org`, which mirrors the essentials) |
| Runners | free hosted pool + optional self-hosted | self-hosted only — you run them |
| Secrets/variables | repo/org Settings → Secrets | repo/user Settings → Actions → Secrets |
| Enable per repo | always on | Settings → Units → enable Actions (and instance-level `FORGEJO__actions__ENABLED`, already set in this course's `.env`) |

Essentials of the dialect you'll use immediately: `${{ secrets.MY_TOKEN }}` for injected secrets (never commit credentials — Module 16), `${{ github.ref }}` / context variables, `if:` conditions on steps/jobs, and `actions/checkout` as step one of nearly every job (the workspace starts *empty* — CI checks out the commit being tested, detached, exactly like Module 05's inspection mode).


[↑ Back to TOC](#table-of-contents)

## 3. Runners — the machinery, demystified

A runner is a daemon that **polls the forge** ("any jobs for my labels?"), executes what it receives, and streams logs back. On GitHub you never see this; on your Forgejo it's the lab's main event. Three things define a runner:

1. **Registration** — a one-time handshake binding the runner to an instance/repo via a registration token (from the forge UI). Produces a `.runner` credentials file.
2. **Labels** — the runner's advertised capabilities; a job's `runs-on:` must match a label. Labels also choose the…
3. **Executor** — *how* the runner isolates each job:

| Executor (label suffix) | Job runs in… | Trade-off |
|-------------------------|--------------|-----------|
| `docker://<image>` | a fresh container per job | clean-room isolation; needs container-in-container plumbing |
| `host` | the runner's own shell | simple, fast; jobs share the runner's environment |
| `lxc` | a VM-ish container | strongest isolation; heaviest |

This course registers its runner with the label **`local:host`** (label name `local`, executor `host`) — jobs execute in the runner *container's* own shell, so a job's `runs-on:` is `local`. Why: the runner already lives inside a rootless Podman container in your pod, so the container layer of isolation exists *around* it; using the host executor inside avoids nested-container complexity while staying honest about what executes where. Because jobs run on the runner image itself, the course builds its own runner image (`localhost/course-git-runner`) that adds Node.js (needed by JavaScript actions such as `actions/checkout`), `curl` and `git` to the stock Forgejo runner. (Production fleets typically run `docker://` executors on dedicated hosts.)

```mermaid
sequenceDiagram
    participant R as "runner container<br/>(course-git-pod)"
    participant F as "Forgejo<br/>(same pod, localhost:1920)"
    R->>F: register (one-time, with token)
    loop forever
        R->>F: any jobs for labels [local]?
        F-->>R: job: workflow X @ commit abc123
        R->>R: checkout abc123, run steps in shell
        R->>F: live logs + verdict
    end
```

The course pod was built for this, but the runner is **opt-in**: only `./scripts/install.sh --with-runner` builds the runner image and installs the `course-git-runner` Quadlet unit, and the unit never starts with the pod. You start it yourself with `systemctl --user start course-git-runner`; until it is registered it just waits. The lab walks the registration.


[↑ Back to TOC](#table-of-contents)

## 4. CI as a merge gate

A green checkmark is decoration until you make it **required**. Both platforms turn workflow verdicts into merge blockers — completing Module 07's protection story and Module 12's enforcement stack:

- **GitHub:** Settings → Branches (or Rulesets) → *Require status checks to pass before merging* → pick the job(s). PRs now show "Required" beside the check; the merge button stays gray until green.
- **Forgejo:** Settings → Branches → protection rule → *Enable Status Check* → add a status-check pattern. Forgejo names each check `<workflow name> / <job> (<event>)`, e.g. `CI / test (pull_request)`, so a glob such as `CI / test*` matches it. Same effect, your hardware.

With that, the full stack reads: client hooks (fast personal feedback) → server hooks (custom push law) → branch protection (workflow shape) → **required CI (slow content verdicts gating merges)**. Each layer catches what the previous can't, none replaces another.


[↑ Back to TOC](#table-of-contents)

## 5. Tag-triggered releases — the Module 08 payoff

The pattern that turns releasing into `git push github v2.0.0`:

```yaml
name: Release
on:
  push:
    tags: ["v*"]

jobs:
  release:
    runs-on: local                   # GitHub: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Build artifact
        run: |
          tar czf tool-${{ github.ref_name }}.tar.gz tool.sh
          sha256sum tool-*.tar.gz > SHA256SUMS
      - name: Create the release with artifacts
        # GitHub: gh release create / softprops/action-gh-release
        # Forgejo: actions/forgejo-release, or tea CLI / API call
        run: echo "platform-specific publish step — see the lab"
```

Event: a tag matching `v*` is pushed — a `push` event narrowed by the `tags:` filter, so branch pushes don't trigger it (Module 08: tags must be *pushed*!). The job builds *from the tagged commit*, attaches artifacts + checksums to a release, and the human's entire release ceremony collapses into: tag, push. The lab builds a working version on both platforms.


[↑ Back to TOC](#table-of-contents)

## 6. CI craft — the habits that keep pipelines likable

- **Fast feedback first:** lint/format in one quick job, tests in another; parallel by default, `needs:` only where truly ordered.
- **Pin your tools** (action versions `@v4`, container image tags) — unpinned CI breaks on other people's schedules.
- **Artifacts over rebuilds:** build once, upload, let later jobs/download deploy the *same* bytes you tested.
- **Secrets via the platform store only** — `${{ secrets.X }}`; a secret in YAML is a secret in history (Module 16's protocol applies).
- **Cache dependencies** keyed on lockfiles — but never cache test results.
- **Keep workflows boring.** Complex logic belongs in scripts the workflow *calls* (versionable, locally runnable); YAML should read like a table of contents.


[↑ Back to TOC](#table-of-contents)

## Summary

- CI = machines verify every push; CD extends to packaging/deploying. Vocabulary: event → workflow (YAML in-repo) → jobs (parallel, on runners) → steps (`run:`/`uses:`).
- One dialect, two homes: `.github/workflows/` vs `.forgejo/workflows/`; `runs-on` means hosted image (GitHub) vs runner label (Forgejo).
- Runners poll the forge; registration binds them, labels route jobs, executors isolate them. Yours: an opt-in container in `course-git-pod`, registered as `local:host`, so jobs say `runs-on: local`.
- Required status checks make CI a merge gate — the final layer of the enforcement stack.
- Tag-push-triggered workflows automate releases end to end; keep pipelines fast, pinned, secret-clean, and boring.

**Next:** the [Module 13 lab](13-ci-cd-platforms-lab.md) — same workflow green on GitHub's hosted runners and on the runner *you* register and operate. Then: composing repositories with submodules and friends.

[← Previous](12-hooks-automation.md) · [Next module: Submodules, Subtrees & Monorepos →](14-submodules-monorepos.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
