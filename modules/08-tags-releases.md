# Module 08 — Tags & Releases

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](07-collaboration-workflows.md) · [Course home](../README.md) · [Lab](08-tags-releases-lab.md) · [Next →](09-rewriting-history.md)

> **Level:** Intermediate · **Theory time:** ~40 min · **Lab time:** ~45 min

Branches move; **tags don't**. A tag is a permanent, human-readable name for one exact commit — "this is v2.1.0", forever. This short module covers the two tag types and when each is right, the surprising ways tags interact with remotes (they don't travel with `git push` by default!), semantic versioning as the naming discipline, and **releases** — the forge layer that turns a tag into a download page with notes and artifacts.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. Two kinds of tags](#1-two-kinds-of-tags)
  - [Lightweight — a bookmark](#lightweight--a-bookmark)
  - [Annotated — a record](#annotated--a-record)
- [2. Tags and remotes — the gotcha everyone hits](#2-tags-and-remotes--the-gotcha-everyone-hits)
- [3. Semantic versioning — naming with meaning](#3-semantic-versioning--naming-with-meaning)
  - [`git describe` — "which release is this build from?"](#git-describe--which-release-is-this-build-from)
- [4. Releases — the forge layer on top of tags](#4-releases--the-forge-layer-on-top-of-tags)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Create lightweight and annotated tags and articulate why releases get annotated ones.
2. List, inspect, delete, and retroactively place tags.
3. Push tags correctly (and explain why they didn't push automatically).
4. Apply semantic versioning to name releases meaningfully.
5. Publish releases with notes and artifacts on GitHub and Forgejo, and use `git describe` to locate any build in history.


[↑ Back to TOC](#table-of-contents)

---

## 1. Two kinds of tags

### Lightweight — a bookmark

```bash
git tag checkpoint-before-refactor
```

A lightweight tag is *exactly* what a branch is — a file containing a commit hash — except it doesn't move when you commit. No author, no date, no message. Fine for private bookmarks ("temp", "demo-state"), wrong for anything public.

### Annotated — a record

```bash
git tag -a v1.4.0 -m "Release 1.4.0: rate limiting, OIDC login"
```

An annotated tag is a **full object** in Git's database: it stores the tagger's name and date, a message, optionally a cryptographic signature (Module 16), and a pointer to the commit. `git show v1.4.0` displays the tag's own metadata *then* the commit. The rule of thumb the whole industry follows:

> **Releases get annotated tags. Always.** A release without "who declared this and when" isn't a release; it's a rumor.

```bash
git tag                          # list all tags
git tag -l "v1.*"                # glob filter
git tag -n3                      # list with first lines of messages
git show v1.4.0                  # inspect fully
git tag -a v1.3.9 9fceb02 -m "Belated tag"   # tag an OLD commit retroactively
git tag -d checkpoint-before-refactor        # delete (locally)
```


[↑ Back to TOC](#table-of-contents)

## 2. Tags and remotes — the gotcha everyone hits

**`git push` does not push tags.** Tags are explicitly not part of the normal branch-push flow; you publish them deliberately:

```bash
git push github v1.4.0           # one tag
git push github --tags           # all tags (lightweight junk included — beware)
git push github --follow-tags    # annotated tags reachable from pushed commits — the good default
git push github --delete v1.4.0  # ⚠️ remove a published tag
```

> 💡 `git config --global push.followTags true` makes every push carry your annotated tags along — set it and forget the whole problem.

Deleting/moving a *published* tag deserves the ⚠️: anyone who already fetched `v1.4.0` keeps their old one — fetches don't update changed tags by default. A moved release tag means two people's "v1.4.0" disagree, the worst kind of confusion. Policy: **published release tags are immutable**; botched a release, tag `v1.4.1`.


[↑ Back to TOC](#table-of-contents)

## 3. Semantic versioning — naming with meaning

Tag names are free-form, but the ecosystem standard is [SemVer](https://semver.org): **MAJOR.MINOR.PATCH**, prefixed `v` by convention:

| Bump | When | Example |
|------|------|---------|
| **MAJOR** | breaking changes — users must adapt | `v1.9.2 → v2.0.0` |
| **MINOR** | new features, backward compatible | `v1.9.2 → v1.10.0` |
| **PATCH** | bug fixes only | `v1.9.2 → v1.9.3` |

Pre-releases append a hyphen: `v2.0.0-rc.1`, `v2.0.0-beta.2`. The forges do **not** infer anything from that suffix: on both GitHub and Forgejo, marking a release as a pre-release is a checkbox you tick when you create the release (*Set as a pre-release* / *Mark as pre-release*). The contract works in reverse, too: a user seeing `1.9.2 → 1.10.0` *knows* their integration won't break. Versioning is communication.

### `git describe` — "which release is this build from?"

```bash
git describe --tags
# v1.4.0-14-g2a7f3b1  →  14 commits after v1.4.0, at commit 2a7f3b1
```

Plain `git describe` considers only **annotated** tags — one more reason release tags should be annotated. `--tags` also considers lightweight tags, so a stray `checkpoint-before-refactor` can win if it is the nearest tag.

Embed that string in builds (`--dirty` appends a marker for uncommitted changes) and any binary in the wild can be traced to its exact commit. On a tagged commit it prints just the tag — the classic "is this an official release?" check.


[↑ Back to TOC](#table-of-contents)

## 4. Releases — the forge layer on top of tags

A **release** is a forge object attached to a tag: rendered release notes, downloadable artifacts (binaries, packages, checksums), and automatic source archives. Like PRs, releases live in the forge database, not in Git — the tag is Git; the page is platform.

| | GitHub | Forgejo |
|--|--------|---------|
| Create | Releases → *Draft a new release* (pick/create tag) | Releases → *New Release* (pick/create tag) |
| Notes | Markdown + *auto-generate from PRs* | Markdown |
| Artifacts | upload binaries; auto source tar/zip | same |
| Pre-release flag | ✓ (checkbox) | ✓ (checkbox) |
| Automation | Actions on tag push (Module 13) | Actions on tag push (Module 13) |

The standard automation pattern (you'll build it in Module 13): pushing a tag matching `v*` triggers CI to test, build, and publish the release with artifacts — so a release becomes a single `git push github v2.0.0`.

```mermaid
flowchart LR
    C["commit on main"] -->|"git tag -a v2.0.0"| T["annotated tag<br/>(Git object)"]
    T -->|"git push github v2.0.0"| F["forge"]
    F -->|"release page"| R["notes + artifacts<br/>+ source archives"]
```

A note on **release branches**: shipping from `main` plus tags covers most teams. Maintaining *several* supported versions at once (a 1.x and a 2.x receiving fixes) adds long-lived `release/1.x` branches with cherry-picked fixes — machinery that belongs to GitFlow contexts (Module 07) and cherry-picking (Module 10).


[↑ Back to TOC](#table-of-contents)

## Summary

- Lightweight tag = unmoving bookmark; annotated tag (`-a -m`) = real object with tagger/date/message — releases always get annotated tags.
- Tags don't push with branches: `git push <remote> <tag>`, or `--follow-tags` (and `push.followTags true`) for annotated ones. Published release tags are immutable — fix forward.
- SemVer (vMAJOR.MINOR.PATCH, `-rc.N` pre-releases) makes version numbers a compatibility contract.
- `git describe --tags` names any commit relative to the latest release — embed it in builds.
- Forge releases attach notes + artifacts to a tag; tag-triggered CI turns releasing into one push.

**Next:** ship `v1.0.0` of something on both platforms in the [Module 08 lab](08-tags-releases-lab.md). Then the course turns advanced: rewriting history.

[← Previous](07-collaboration-workflows.md) · [Next module: Rewriting History →](09-rewriting-history.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
