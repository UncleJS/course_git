# Lab 01 — Why Version Control?

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](01-why-version-control.md) · [Course home](../README.md) · [Next module →](02-git-fundamentals.md)

> **Goal:** experience the problem version control solves, then explore real project history on both platforms — and use a forge superpower GitHub users rarely see: mirroring someone else's repository into your own instance.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — Life without version control (both tracks)](#part-1--life-without-version-control-both-tracks)
- [Part 2 — Reading real history (Track A: GitHub)](#part-2--reading-real-history-track-a-github)
- [Part 3 — Your forge can *mirror* (Track B: Forgejo)](#part-3--your-forge-can-mirror-track-b-forgejo)
- [Part 4 — Spot the forge layer (both tracks)](#part-4--spot-the-forge-layer-both-tracks)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Lab 00 completed: Forgejo running on http://localhost:1920, SSH working for both platforms.


[↑ Table of Contents](#table-of-contents)

---

## Part 1 — Life without version control (both tracks)

Feel the pain first.

1. Simulate the copy-and-rename workflow:

   ```bash
   cd ~/git-course-labs
   mkdir no-vcs && cd no-vcs
   echo "Welcome to our project" > notes.txt
   cp notes.txt notes-v2.txt
   echo "TODO: fix the welcome wording" >> notes-v2.txt
   cp notes-v2.txt notes-v2-final.txt
   sed -i 's/Welcome/Hello and welcome/' notes-v2-final.txt
   cp notes-v2-final.txt notes-final-REALLY.txt
   echo "Do not edit the other copies!!" >> notes-final-REALLY.txt
   ls
   ```

2. Now answer — honestly, using only what's on disk:
   - Which file is current?
   - What exactly changed between `notes-v2.txt` and `notes-v2-final.txt`? (Try `diff notes-v2.txt notes-v2-final.txt` — you have *what*, but not *why* or *who* or *when*.)
   - If a teammate had been editing `notes-v2.txt` while you made `notes-v2-final.txt`, how would you combine the work?

3. Keep this directory; you'll convert it to a real repository in Lab 02.


[↑ Table of Contents](#table-of-contents)

## Part 2 — Reading real history (Track A: GitHub)

Explore a mature project's history *without cloning anything* — forges render history beautifully.

1. Open https://github.com/git/git (Git's own source code — versioned in Git, hosted on GitHub).
2. Click the **commit count** (top of the file list) to browse history. Pick any commit and observe the anatomy: an ID (hash), an author, a date, a message explaining *why*, and the exact diff.
3. Open a file (e.g., `README.md`) → click **Blame**. Every line is annotated with the commit that last touched it. Click one annotation: you've just answered "*why is this line here?*" for a 20-year-old project in three clicks.
4. Click **Insights → Contributors**. Thousands of people; this coordination is the distributed model at work.


[↑ Table of Contents](#table-of-contents)

## Part 3 — Your forge can *mirror* (Track B: Forgejo)

Now do something GitHub can't do for you: pull a complete, self-updating copy of a public repository into **your own** forge. This demonstrates "every clone is a full repository" at platform scale.

1. On http://localhost:1920 click **＋ → New Migration → Git**.
2. Migrate / Clone From URL: `https://github.com/githubtraining/hellogitworld.git` (a small training repo — quick to mirror).
3. Tick **This repository will be a mirror**, leave owner as `coursemaster`, name it `hellogitworld`, and click **Migrate Repository**.
4. When the migration finishes, browse it on *your* forge:
   - Open the **Commits** view: the entire history — every author, date, message — is now on your machine. GitHub contributed nothing but the bytes; the history lives in the Git data itself.
   - Open a file and use Forgejo's **Blame** view — same archaeology as Part 2, same data, different forge. *That* is the Git/forge boundary made visible.
5. Verify the third generation claim concretely — clone your mirror and inspect it offline:

   ```bash
   cd ~/git-course-labs
   git clone forgejo-local:coursemaster/hellogitworld.git
   cd hellogitworld
   git log --oneline | head -20
   git log --oneline | wc -l     # full history, on your disk
   ```

   ✅ You now hold the complete history in three places (GitHub, your Forgejo, your clone) — and no place is architecturally special.


[↑ Table of Contents](#table-of-contents)

## Part 4 — Spot the forge layer (both tracks)

For the same `hellogitworld` project, compare what each platform shows:

| Look at… | GitHub (`githubtraining/hellogitworld`) | Your Forgejo mirror |
|----------|------------------------------------------|---------------------|
| Commits, diffs, blame | identical | identical |
| Issues, pull requests | GitHub's own | empty — these never were Git data |
| Stars / watchers | GitHub's own | your instance's own |

Write down (really — one sentence each): which features you used today are **Git**, and which are **forge**?


[↑ Table of Contents](#table-of-contents)

---

## Check your understanding

1. Name three questions the copy-and-rename scheme in Part 1 cannot answer that a VCS answers trivially.
2. In a centralized VCS, what happens to the team's ability to view history when the server is unreachable? And in Git?
3. Your Forgejo mirror of `hellogitworld` contains the project's full history. Where did that history come from — GitHub's database, or the Git repository data itself?
4. Why are issues and pull requests *not* part of what got mirrored by `git clone`?
5. True or false: deleting the GitHub copy of a project with 50 active clones destroys the project's history.

<details>
<summary>Answers</summary>

1. What exactly changed and why; who changed it and when; which version is authoritative (also: how to merge concurrent edits).
2. Centralized: history lives only on the server, so it's unavailable (and commits are impossible). Git: the full history is in every clone — everything except sync keeps working.
3. From the Git repository data itself — commits, authors, messages are stored in the repo, which any party can copy in full.
4. They are forge features stored in the platform's own database, outside the Git object store; `git clone` transfers only Git data.
5. False — any of the 50 clones contains the complete history and could seed a new hub.

</details>

[← Theory](01-why-version-control.md) · [Next module: Git Fundamentals →](02-git-fundamentals.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
