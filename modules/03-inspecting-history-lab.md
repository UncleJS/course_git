# Lab 03 — Inspecting History

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](03-inspecting-history.md) · [Course home](../README.md) · [Next module →](04-undoing-things.md)

> **Goal:** answer real questions against a non-trivial history with `log`, revision syntax, `diff`, `show`, and `blame` — then answer the same questions in the GitHub and Forgejo web UIs.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — Build your interrogation room (both tracks)](#part-1--build-your-interrogation-room-both-tracks)
- [Part 2 — History as a database (CLI)](#part-2--history-as-a-database-cli)
- [Part 3 — Revision syntax gymnastics](#part-3--revision-syntax-gymnastics)
- [Part 4 — Blame: find the why](#part-4--blame-find-the-why)
- [Part 5 — Track A: the same questions on GitHub](#part-5--track-a-the-same-questions-on-github)
- [Part 6 — Track B: the same questions on Forgejo](#part-6--track-b-the-same-questions-on-forgejo)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–02 done. You'll reuse the `hellogitworld` mirror from Lab 01 (if you skipped it, do Lab 01 Part 3 first).


[↑ Table of Contents](#table-of-contents)

---

## Part 1 — Build your interrogation room (both tracks)

1. Work in your local clone of the mirror:

   ```bash
   cd ~/git-course-labs/hellogitworld
   git log --oneline | wc -l        # a few dozen commits — enough to query
   ```

2. Set up the course alias and use it as your default view from now on:

   ```bash
   git config --global alias.lg "log --oneline --graph --all --decorate"
   git lg | head -25
   ```


[↑ Table of Contents](#table-of-contents)

## Part 2 — History as a database (CLI)

Answer each question; jot the command you used — that's the real deliverable.

1. **Shapes:** show the last 5 commits with per-file statistics.
   <sub>(`git log -5 --stat`)</sub>
2. **By author:** list commits whose author matches `Matthew`. How many?
   <sub>(`git log --oneline --author="Matthew" | wc -l`)</sub>
3. **By message:** find commits whose message mentions `README`.
   <sub>(`git log --oneline --grep="README"`)</sub>
4. **By path:** the full history of just the file `README.txt`, oldest first.
   <sub>(`git log --oneline --reverse -- README.txt`)</sub>
5. **Authorship summary:** who are the top contributors by commit count?
   <sub>(`git shortlog -sn`)</sub>


[↑ Table of Contents](#table-of-contents)

## Part 3 — Revision syntax gymnastics

1. Show `HEAD~3` — subject and stat only:

   ```bash
   git show --stat HEAD~3
   ```

2. What changed in total over the last four commits?

   ```bash
   git diff HEAD~4 HEAD --stat
   ```

3. Read a file *as it was* several commits ago, without checking anything out:

   ```bash
   git show HEAD~5:README.txt
   ```

4. Find the youngest commit mentioning `build` by search syntax, then open it:

   ```bash
   git show :/build
   ```

5. Compare branch tips (the mirror has several historical branches):

   ```bash
   git branch -a                       # see what exists
   git log --oneline main..origin/git-flow 2>/dev/null || git log --oneline master..origin/git-flow
   ```

   💡 Older repos use `master` as the default branch name — adjust as needed. The `A..B` output reads as "commits B has that A doesn't".


[↑ Table of Contents](#table-of-contents)

## Part 4 — Blame: find the why

1. Pick the first line in `README.txt` and identify the commit that last touched it:

   ```bash
   git blame -L 1,1 README.txt
   ```

2. Open that commit (use the hash blame printed):

   ```bash
   git show <hash>
   ```

   The message + diff together answer *why the line exists*. This two-step — blame, then show — is the single most useful debugging move in Git.

3. Try blame at an earlier point in time, to see "who touched it before that":

   ```bash
   git blame <hash>~1 -- README.txt 2>/dev/null || echo "file may not exist that far back — also an answer!"
   ```


[↑ Table of Contents](#table-of-contents)

## Part 5 — Track A: the same questions on GitHub

On https://github.com/githubtraining/hellogitworld :

1. **Commits** view → confirm the same history you saw in `git lg`.
2. Open `README.txt` → **Blame**. Find the same commit as Part 4 step 1. Click it — GitHub's commit page is `git show` rendered in HTML.
3. Use the compare page: edit the URL to `https://github.com/githubtraining/hellogitworld/compare/<older-hash>...<newer-hash>` with two hashes from Part 3 step 2. Confirm it matches your CLI diff.
4. **Insights → Contributors** → compare against your `git shortlog -sn`.


[↑ Table of Contents](#table-of-contents)

## Part 6 — Track B: the same questions on Forgejo

On http://localhost:1920/coursemaster/hellogitworld :

1. **Commits** view → same history again, your hardware this time.
2. Open `README.txt` → **Blame** button. Same annotations, same hashes.
3. Use Forgejo's compare URL: `http://localhost:1920/coursemaster/hellogitworld/compare/<older-hash>...<newer-hash>`.
4. Repo **Activity** page → authorship overview.

✅ Three interfaces — CLI, GitHub, Forgejo — one history, identical hashes everywhere. The data *is* the repo; the platforms are lenses.


[↑ Table of Contents](#table-of-contents)

---

## Check your understanding

1. What does `A..B` select, in plain words? And what question does `origin/main..main` answer?
2. `HEAD~2` vs `HEAD^2` — what's the difference, and which only makes sense on a merge commit?
3. You suspect a bug was introduced in the last week by a specific teammate, somewhere under `src/api/`. Compose the single `git log` command.
4. A line's blame points at a commit titled "Reformat with prettier". How do you find the *meaningful* last change?
5. What does `git show v1.0` display beyond what `git show <commit-hash>` would, when `v1.0` is an annotated tag?

<details>
<summary>Answers</summary>

1. Commits reachable from B but not from A — "what B has that A lacks". `origin/main..main`: the commits you have locally that you haven't pushed yet.
2. `HEAD~2` walks two first-parent generations back; `HEAD^2` selects the *second parent* of HEAD itself — which exists only when HEAD is a merge commit.
3. `git log --since="1 week ago" --author="<name>" -- src/api/`
4. Re-run blame anchored before the noise commit (`git blame <reformat-hash>~1 -- <file>`) or use `git blame -w` to ignore whitespace-only changes.
5. The tag object's own metadata — tagger, date, and the tag message — followed by the commit it points to.

</details>

[← Theory](03-inspecting-history.md) · [Next module: Undoing Things →](04-undoing-things.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
