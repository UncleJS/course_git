# Module 12 — Hooks & Automation

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](11-debugging-with-git.md) · [Course home](../README.md) · [Lab](12-hooks-automation-lab.md) · [Next →](13-ci-cd-platforms.md)

> **Level:** Advanced · **Theory time:** ~55 min · **Lab time:** ~60 min

Git fires events — about to commit, about to push, just received a push — and **hooks** are the scripts you attach to them. Hooks are how teams convert "please remember to…" into "the tool won't let you forget": lint before commit, validate the message format, run tests before push, enforce policy at the server. This module covers the client-side hooks every developer should wield, the sharing problem (`core.hooksPath` and hook managers), and — exploiting your self-hosted Forgejo — genuine **server-side hooks**, the layer GitHub never lets you touch.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. The mechanism](#1-the-mechanism)
- [2. The client-side hooks that matter](#2-the-client-side-hooks-that-matter)
  - [A production-quality `pre-commit`](#a-production-quality-pre-commit)
  - [A `commit-msg` enforcing Conventional Commits](#a-commit-msg-enforcing-conventional-commits)
  - [A `pre-push` guard](#a-pre-push-guard)
- [3. The honesty clause: client hooks are conveniences](#3-the-honesty-clause-client-hooks-are-conveniences)
  - [Sharing hooks anyway — `core.hooksPath`](#sharing-hooks-anyway--corehookspath)
- [4. Server-side hooks — the actual law](#4-server-side-hooks--the-actual-law)
- [5. The enforcement stack — who actually guards what](#5-the-enforcement-stack--who-actually-guards-what)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Explain the hook mechanism: where hooks live, how they're enabled, what their exit code means.
2. Write practical `pre-commit`, `commit-msg`, and `pre-push` hooks.
3. Explain why client hooks can never be *policy*, and what `--no-verify` implies.
4. Share hooks across a team with `core.hooksPath` (and know of the pre-commit framework).
5. Install a server-side `pre-receive` hook on your Forgejo and watch it reject a push.
6. Place hooks correctly relative to protected branches and CI in the enforcement stack.


[↑ Back to TOC](#table-of-contents)

---

## 1. The mechanism

Every repository is born with hooks — look:

```bash
ls .git/hooks/
# pre-commit.sample  commit-msg.sample  pre-push.sample  …
```

Each `.sample` documents one event. A hook becomes live the moment a file with the right name (no `.sample`) is **executable** in that directory:

```bash
mv .git/hooks/pre-commit.sample .git/hooks/pre-commit   # or write your own
chmod +x .git/hooks/pre-commit
```

The contract is brutally simple: Git runs the script at the event; for the `pre-*` family, **exit 0 lets the operation proceed; any non-zero exit aborts it**. Stdout/stderr go to the user's terminal. Any language works — shell, Python, a compiled binary — it just has to be executable.

```mermaid
flowchart LR
    A["git commit"] --> B{"pre-commit<br/>exit 0?"}
    B -->|no| X["commit ABORTED"]
    B -->|yes| C["message composed"]
    C --> D{"commit-msg<br/>exit 0?"}
    D -->|no| X2["commit ABORTED"]
    D -->|yes| E["commit created"]
```


[↑ Back to TOC](#table-of-contents)

## 2. The client-side hooks that matter

Of the ~15 client hooks, four do nearly all the real-world work:

| Hook | Fires | Receives | Classic uses |
|------|-------|----------|--------------|
| `pre-commit` | before the commit message is even asked for | nothing (inspect the *index*) | lint, format check, forbid debug artifacts, block large files |
| `commit-msg` | after the message is written | path to the message file | enforce message conventions (issue IDs, Conventional Commits) |
| `pre-push` | before anything is sent | remote name/URL; ref updates on stdin | run the test suite, forbid pushing to `main`, scan for secrets |
| `post-checkout` / `post-merge` | after switching/merging | `post-checkout`: previous HEAD, new HEAD, and a flag (1 = branch switch, 0 = file checkout); `post-merge`: a flag (1 = squash merge) | reinstall dependencies when lockfiles changed, warm caches |

### A production-quality `pre-commit`

```bash
#!/usr/bin/env bash
# .git/hooks/pre-commit — check what is STAGED, not what's lying around
set -euo pipefail

# 1. Block leftover conflict markers and whitespace errors (built-in check)
git diff --cached --check

# 2. Block debug droppings in staged JS/TS — inspect only the ADDED lines of the staged diff
#    (not the working tree, and not console.log that is already committed)
if git diff --cached -U0 --diff-filter=ACM -- '*.js' '*.ts' | grep -q '^+.*console\.log'; then
    echo "✗ console.log in staged changes — remove or use --no-verify if intentional" >&2
    exit 1
fi

# 3. Block accidentally staged big files (>5 MB); -z + read -d '' survives spaces in names
while IFS= read -r -d '' f; do
    size=$(git cat-file -s ":$f")
    if [ "$size" -gt 5242880 ]; then
        echo "✗ $f is >5MB — large files belong in LFS (Module 15)" >&2
        exit 1
    fi
done < <(git diff --cached --name-only -z --diff-filter=ACM)
```

Note the discipline: the hook inspects **the staged content** (`--cached`, `:$f`), not the working tree — Module 02's index distinction paying off again. A hook that checks the working tree approves things you didn't stage and rejects things you didn't commit.

### A `commit-msg` enforcing Conventional Commits

```bash
#!/usr/bin/env bash
# .git/hooks/commit-msg — $1 is the path to the proposed message
msg_file="$1"
subject=$(head -1 "$msg_file")
# Let Git's own generated subjects through: fixup!/squash!/amend! (Module 09), revert, merge
if printf '%s\n' "$subject" | grep -qE '^((fixup|squash|amend)! |Revert |Merge )'; then
    exit 0
fi
pattern='^(feat|fix|docs|style|refactor|test|chore)(\(.+\))?!?: .{1,72}'
if ! printf '%s\n' "$subject" | grep -qE "$pattern"; then
    echo "✗ Message must follow Conventional Commits, e.g.:" >&2
    echo "    feat(auth): add token refresh" >&2
    exit 1
fi
```

[Conventional Commits](https://www.conventionalcommits.org) (`type(scope): subject`) is worth adopting even solo: machine-parseable history → automated changelogs and SemVer bumps (Module 08 meets automation).

### A `pre-push` guard

```bash
#!/usr/bin/env bash
# .git/hooks/pre-push — stdin: <local-ref> <local-oid> <remote-ref> <remote-oid> per line
while read -r local_ref local_oid remote_ref remote_oid; do
    if [ "$remote_ref" = "refs/heads/main" ]; then
        echo "✗ Direct push to main — open a PR instead (Module 07)" >&2
        exit 1
    fi
done
exec ./run-fast-tests.sh         # the hook's exit code = the tests' exit code
```


[↑ Back to TOC](#table-of-contents)

## 3. The honesty clause: client hooks are conveniences

Two structural truths put a ceiling on client hooks:

1. **They're trivially skipped:** `git commit --no-verify` / `git push --no-verify` bypass them, by design.
2. **They don't clone:** `.git/hooks/` is *not part of the repository*. Every clone starts with samples only; nothing you write there reaches teammates via push.

So client hooks are **seatbelts you put on yourself** — excellent for catching your own mistakes early, useless as enforcement. Policy needs the server (§5) or CI (Module 13). `--no-verify` isn't a security hole; it's an honest admission of where the trust boundary actually is.

### Sharing hooks anyway — `core.hooksPath`

The standard pattern versions the hooks *next to* the code and points Git at them:

```bash
mkdir githooks                     # committed directory, hooks inside, chmod +x
git config core.hooksPath githooks # each developer runs once (or a setup script does)
```

Now hook improvements ride ordinary commits and PRs. (The popular [pre-commit framework](https://pre-commit.com) industrializes this — declarative `.pre-commit-config.yaml`, language-isolated checks — but note it's a Python tool; on this course's host-OS contract you'd run it inside a container. The lab sticks to plain `core.hooksPath`, which needs nothing but shell.)


[↑ Back to TOC](#table-of-contents)

## 4. Server-side hooks — the actual law

When a push arrives, the *receiving* repository fires its own hooks — and these **cannot be skipped by any client flag**, because they run on the server, outside the pusher's control:

| Hook | Fires | Power |
|------|-------|-------|
| `pre-receive` | once per push, before any ref updates; full list on stdin | accept/reject the **entire push** |
| `update` | once per ref being updated | accept/reject **per branch** |
| `post-receive` | after refs update | no veto — notifications, deploy triggers, mirrors |

This is the mechanism behind every "the server refused my push" you've met in this course: Lab 07's protected `main` and Lab 09's blocked force-push are forge-managed `pre-receive` logic. GitHub runs such hooks for you but **never lets you write them** (their cloud, their rules). Your Forgejo is your server — so you get to write the law yourself.

On Forgejo, custom hooks live inside the repository's server-side directory:

```
<forgejo-data>/git/repositories/<owner>/<repo>.git/hooks/pre-receive.d/<your-hook>
```

Forgejo's own `pre-receive` runs everything in `pre-receive.d/`, its internal logic included — your script *adds* law without replacing the forge's. The input contract: one line per ref on stdin — `<old-oid> <new-oid> <refname>` — and the usual exit-code verdict. A policy hook that forbids tag deletion:

```bash
#!/usr/bin/env bash
# the "zero" OID: 40 zeros in a SHA-1 repo, 64 in a SHA-256 one — derive it instead of hard-coding
zero=$(git hash-object --stdin </dev/null | tr '0-9a-f' '0')
while read -r old new ref; do
    case "$ref" in refs/tags/*)
        if [ "$new" = "$zero" ]; then
            echo "✗ POLICY: tags are immutable here — cut a new release instead (Module 08)" >&2
            exit 1
        fi ;;
    esac
done
exit 0
```

(The lab installs one with `podman exec` into the Forgejo container — bring your Module 00 ops skills.)


[↑ Back to TOC](#table-of-contents)

## 5. The enforcement stack — who actually guards what

Hooks, protections, CI: three layers, often confused, cleanly separable by *where they run* and *who controls them*:

| Layer | Runs | Skippable by dev? | Right job |
|-------|------|--------------------|-----------|
| Client hooks | dev's machine | yes (`--no-verify`) | fast feedback, personal seatbelt |
| Protected branches (Module 07) | forge config | no | workflow shape: PRs required, approvals, no force-push |
| Server hooks (`pre-receive`) | forge server | no | custom *content/ref* law: message formats, tag immutability, file bans |
| CI (Module 13) | runners | no (but post-hoc) | anything slow: tests, builds, scans — gating *merges*, not pushes |

Design rule: **fast checks early and locally (client hooks), shape rules in forge config (protections), custom law at the server (pre-receive), slow verdicts in CI.** A push should fail in milliseconds for a malformed message — not after a 10-minute pipeline.


[↑ Back to TOC](#table-of-contents)

## Summary

- Hooks = executable files on event names; `pre-*` exit codes gate the operation. Live in `.git/hooks/`, which never clones.
- The big four client hooks: `pre-commit` (inspect the *index*), `commit-msg` (message file), `pre-push` (refs on stdin), `post-checkout/merge` (environment upkeep).
- Client hooks are skippable seatbelts (`--no-verify`) — share them via committed `core.hooksPath`, but never call them policy.
- Server hooks (`pre-receive`/`update`/`post-receive`) are unskippable law; on your Forgejo you write them yourself in `pre-receive.d/`. GitHub's equivalents are config-only (protections/rulesets).
- The stack: client hooks for speed, branch protection for shape, server hooks for law, CI for slow verdicts.

**Next:** the [Module 12 lab](12-hooks-automation-lab.md) — build the seatbelts, bypass them, then install real law on your own server and watch it hold. Then Module 13 adds the heavy machinery: CI/CD.

[← Previous](11-debugging-with-git.md) · [Next module: CI/CD with Git Platforms →](13-ci-cd-platforms.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
