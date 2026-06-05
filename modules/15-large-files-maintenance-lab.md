# Lab 15 — Large Files & Repo Maintenance

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](15-large-files-maintenance.md) · [Course home](../README.md) · [Next module →](16-signing-security.md)

> **Goal:** bloat a repository measurably, prove that deletion doesn't fix it, adopt LFS on both platforms (reading a pointer file with your own eyes — and finding the actual bytes on your Forgejo volume), rewrite history to truly remove the bloat, and run real maintenance.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — Manufacture the problem](#part-1--manufacture-the-problem)
- [Part 2 — LFS from day one (the right way)](#part-2--lfs-from-day-one-the-right-way)
- [Part 3 — Repair the bloated repo (history surgery)](#part-3--repair-the-bloated-repo-history-surgery)
- [Part 4 — Maintenance as a habit](#part-4--maintenance-as-a-habit)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–14 done. `git lfs` installed on the host (`git lfs version`); if missing, install via your distro package (`git-lfs`).


[↑ Table of Contents](#table-of-contents)

---

## Part 1 — Manufacture the problem

1. A repo with a "video asset" that gets re-edited:

   ```bash
   cd ~/git-course-labs
   mkdir bloat-lab && cd bloat-lab && git init
   echo "# Bloat lab" > README.md && git add . && git commit -m "docs: initial"
   for v in 1 2 3 4 5; do
     dd if=/dev/urandom of=promo.bin bs=1M count=5 status=none   # 5 MB of incompressible "video"
     git add promo.bin && git commit -q -m "media: promo edit v$v"
   done
   ```

2. Measure the damage:

   ```bash
   du -sh .git                          # ~25 MB for one 5 MB file
   git count-objects -vH
   ```

3. Prove the trap — delete the file, measure again:

   ```bash
   git rm promo.bin && git commit -m "remove promo video"
   git gc --quiet --prune=now
   du -sh .git                          # STILL ~25 MB — history keeps all five versions
   ```

4. Find the culprits the systematic way (your forensic pipeline for any repo):

   ```bash
   git rev-list --objects --all \
     | git cat-file --batch-check='%(objecttype) %(objectname) %(objectsize) %(rest)' \
     | awk '/^blob/ {print $3, $4}' | sort -rn | head -5
   ```


[↑ Table of Contents](#table-of-contents)

## Part 2 — LFS from day one (the right way)

1. A fresh repo, tracked properly *before* the first binary (create empty `lfs-lab` on **both** platforms):

   ```bash
   cd ~/git-course-labs
   mkdir lfs-lab && cd lfs-lab && git init
   git lfs install
   git lfs track "*.bin"
   cat .gitattributes                   # *.bin filter=lfs diff=lfs merge=lfs -text
   git add .gitattributes && git commit -m "chore: LFS for binary assets"
   ```

2. Commit a binary and inspect what history *actually* stores:

   ```bash
   dd if=/dev/urandom of=model.bin bs=1M count=5 status=none
   git add model.bin && git commit -m "assets: add model"
   git cat-file -p HEAD:model.bin
   ```

   ✅ A three-line **pointer**: `version …`, `oid sha256:…`, `size 5242880`. The 5 MB lives in `.git/lfs/objects/`, not in the commit:

   ```bash
   du -sh .git/objects .git/lfs
   git lfs ls-files
   ```

3. Push to both platforms:

   ```bash
   git remote add github  git@github.com:<your-username>/lfs-lab.git
   git remote add forgejo forgejo-local:coursemaster/lfs-lab.git
   git push -u github main              # watch the separate "Uploading LFS objects" phase
   git push -u forgejo main
   ```

4. Verify each platform understood:
   - **Track A (GitHub):** open `model.bin` in the repo — GitHub shows "Stored with Git LFS".
   - **Track B (Forgejo):** open the file at http://localhost:1920/coursemaster/lfs-lab — same LFS badge. Then the self-hosted privilege — *find the actual bytes on your volume*:

     ```bash
     podman exec course-git-forgejo find /data/git/lfs -type f -size +1M | head -3
     ```

     That's the LFS content store living on `course-git-forgejo-data` — and a reminder: backing up a forge means volumes, not just Git data.

5. The clone experience:

   ```bash
   cd ~/git-course-labs
   git clone forgejo-local:coursemaster/lfs-lab.git lfs-clone
   cd lfs-clone && ls -lh model.bin     # full 5 MB — smudge filter fetched it on checkout
   git lfs ls-files && cd .. && rm -rf lfs-clone
   ```


[↑ Table of Contents](#table-of-contents)

## Part 3 — Repair the bloated repo (history surgery)

Back to `bloat-lab` — migrate its committed binaries into LFS, history-wide:

1. ⚠️ Pre-flight (the checklist matters more than the command): this repo is unshared, so the Golden Rule permits. Take a safety copy anyway:

   ```bash
   cd ~/git-course-labs
   cp -r bloat-lab bloat-lab.backup
   cd bloat-lab
   ```

2. Rewrite:

   ```bash
   git lfs migrate import --include="*.bin" --everything
   git log --oneline                    # same messages — NEW hashes (verify: compare with backup)
   git cat-file -p HEAD~1:promo.bin 2>/dev/null | head -3   # historical commits now hold pointers
   ```

3. Reclaim the space (the old objects linger until pruned):

   ```bash
   git reflog expire --expire=now --all
   git gc --prune=now --aggressive
   du -sh .git                          # megabytes → small; .git/lfs holds the content now
   ```

4. Publish to a **fresh** Forgejo repo (`bloat-lab-clean`) — rewritten history goes to clean remotes:

   ```bash
   git remote add forgejo forgejo-local:coursemaster/bloat-lab-clean.git
   git push -u forgejo main
   ```

   💡 Had this been shared: freeze, announce, force-push, **everyone re-clones** — re-read the theory's checklist now, while the rewrite is fresh in your hands.


[↑ Table of Contents](#table-of-contents)

## Part 4 — Maintenance as a habit

1. On any sizeable repo (use your `hellogitworld` clone):

   ```bash
   cd ~/git-course-labs/hellogitworld
   git count-objects -vH                # before
   git gc
   git count-objects -vH                # after: loose objects → pack
   ls .git/objects/pack/                # the packfile(s) + idx
   ```

2. Enroll the repo in scheduled background care, and see what it wired up:

   ```bash
   git maintenance start
   git config --get-all maintenance.repo --global 2>/dev/null || git config --list | grep maintenance | head -5
   systemctl --user list-timers | grep -i git || echo "(scheduler entries vary by platform)"
   git maintenance run --task=commit-graph   # run one task by hand
   ```

3. **Server-side housekeeping (Track B privilege):** Forgejo → **Site Administration → Self Checks / Monitoring → (Dashboard)**: run *Garbage collect all repositories* — the same `gc`, fleet-wide, via the UI. On GitHub this happens invisibly; on your forge, you're the one who pushes the button.

4. Clean up the experiment debris:

   ```bash
   rm -rf ~/git-course-labs/bloat-lab.backup
   ```


[↑ Table of Contents](#table-of-contents)

---

## Check your understanding

1. Why did deleting `promo.bin` (Part 1 step 3) leave `.git` at ~25 MB, and what *single category* of operation could shrink it?
2. What does a commit literally contain for an LFS-tracked file, and which two Git mechanisms swap content in and out transparently?
3. Why must `.gitattributes` be committed for LFS to work for teammates?
4. After `git lfs migrate import --everything`, why did every commit hash change — including commits that never touched a binary?
5. What's the difference between what `git gc` does and what `git maintenance start` does?

<details>
<summary>Answers</summary>

1. All five historical versions remained reachable from earlier commits — deletion only changes new snapshots. Only history rewriting (e.g. `filter-repo`, `lfs migrate`) removes them.
2. A ~130-byte pointer file (version, sha256 oid, size). The `clean` filter (on add) replaces content with the pointer; the `smudge` filter (on checkout) fetches and restores content.
3. The tracking patterns live there; a clone without it wouldn't apply the LFS filters and would commit real binaries (or fail to smudge pointers) — the configuration must travel with the repo.
4. Rewriting any ancestor changes its hash; every descendant references its parent's hash, so the change cascades through the entire subsequent history (Module 02's hash-chaining).
5. `gc` is a one-shot repack-and-prune; `maintenance start` registers recurring scheduled tasks (commit-graph, prefetch, incremental repack…) that keep the repo continuously optimized without big pauses.

</details>

[← Theory](15-large-files-maintenance.md) · [Next module: Signing & Security →](16-signing-security.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
