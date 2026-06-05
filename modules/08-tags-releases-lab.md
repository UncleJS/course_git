# Lab 08 — Tags & Releases

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](08-tags-releases.md) · [Course home](../README.md) · [Next module →](09-rewriting-history.md)

> **Goal:** tag a release history with SemVer, hit the tags-don't-push gotcha on purpose, publish real releases with notes and an artifact on both platforms, and trace a "production build" back to its commit with `git describe`.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — A product with history](#part-1--a-product-with-history)
- [Part 2 — Tag types, felt](#part-2--tag-types-felt)
- [Part 3 — The push gotcha](#part-3--the-push-gotcha)
- [Part 4 — SemVer in motion](#part-4--semver-in-motion)
- [Part 5 — Track A: a GitHub Release](#part-5--track-a-a-github-release)
- [Part 6 — Track B: a Forgejo Release](#part-6--track-b-a-forgejo-release)
- [Part 7 — Tag hygiene](#part-7--tag-hygiene)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–07 done.


[↑ Table of Contents](#table-of-contents)

---

## Part 1 — A product with history

```bash
cd ~/git-course-labs
mkdir release-lab && cd release-lab && git init
cat > tool.sh <<'EOF'
#!/usr/bin/env bash
echo "tool: processing $1"
EOF
chmod +x tool.sh
git add . && git commit -m "Initial working tool"
echo 'echo "done."' >> tool.sh
git add . && git commit -m "Add completion message"
```


[↑ Table of Contents](#table-of-contents)

## Part 2 — Tag types, felt

1. One of each:

   ```bash
   git tag checkpoint                                  # lightweight
   git tag -a v1.0.0 -m "First stable release: basic processing"
   git tag -n2
   ```

2. Inspect the difference:

   ```bash
   git show checkpoint | head -5     # goes straight to the commit — no tag metadata
   git show v1.0.0 | head -8         # tagger, date, message, THEN the commit
   git cat-file -t checkpoint        # commit  (just a pointer)
   git cat-file -t v1.0.0            # tag     (a real object)
   ```

3. Tag retroactively — the *first* commit deserved a label too:

   ```bash
   git log --oneline --reverse | head -1        # grab its hash
   git tag -a v0.9.0 <first-hash> -m "Beta before completion message"
   git tag
   ```


[↑ Table of Contents](#table-of-contents)

## Part 3 — The push gotcha

1. Create `release-lab` (empty) on both platforms; wire and push as usual:

   ```bash
   git remote add github  git@github.com:<your-username>/release-lab.git
   git remote add forgejo forgejo-local:coursemaster/release-lab.git
   git push -u github main && git push forgejo main
   ```

2. Now check both web UIs → Tags / Releases: **empty**. Branches pushed; tags didn't. Fix it deliberately, two different ways:

   ```bash
   git push github v1.0.0 v0.9.0          # explicit list
   git push forgejo --follow-tags          # annotated-and-reachable (note: skips 'checkpoint' — lightweight!)
   git push forgejo v0.9.0                 # … --follow-tags only sends tags on pushed commits; be explicit when in doubt
   ```

3. Set the forget-proof config:

   ```bash
   git config --global push.followTags true
   ```


[↑ Table of Contents](#table-of-contents)

## Part 4 — SemVer in motion

1. A backward-compatible feature → MINOR:

   ```bash
   sed -i 's/processing \$1/processing ${1:-stdin}/' tool.sh
   git add . && git commit -m "Support stdin when no file given"
   git tag -a v1.1.0 -m "1.1.0: optional input argument"
   ```

2. A bug fix → PATCH:

   ```bash
   echo '# fix: handle empty input' >> tool.sh
   git add . && git commit -m "Handle empty input gracefully"
   git tag -a v1.1.1 -m "1.1.1: empty-input fix"
   ```

3. Push everything (`push.followTags` now carries the tags):

   ```bash
   git push github main && git push forgejo main
   ```

4. Locate a hypothetical production build:

   ```bash
   git describe --tags               # v1.1.1 — exactly on a release
   git commit --allow-empty -m "Post-release work"
   git describe --tags               # v1.1.1-1-g<hash> — 1 commit past v1.1.1
   git describe --tags --dirty       # add an uncommitted change to see "-dirty"
   ```


[↑ Table of Contents](#table-of-contents)

## Part 5 — Track A: a GitHub Release

1. Repo → **Releases → Draft a new release** → choose existing tag `v1.1.0`.
2. Title `v1.1.0 — stdin support`; click **Generate release notes** (GitHub drafts from commit/PR history); edit to taste.
3. Build and attach an artifact:

   ```bash
   tar czf tool-1.1.0.tar.gz tool.sh
   sha256sum tool-1.1.0.tar.gz > SHA256SUMS
   ```

   Drag both files into the release assets. Publish.
4. Note what GitHub added automatically: source code (zip / tar.gz) archives for the tag. Download one and check it contains exactly the tagged tree.


[↑ Table of Contents](#table-of-contents)

## Part 6 — Track B: a Forgejo Release

1. http://localhost:1920/coursemaster/release-lab → **Releases → New Release**.
2. Tag: pick existing `v1.1.1`; title `v1.1.1 — empty-input fix`; write Markdown notes (Forgejo renders them identically).
3. Attach the same `tool-1.1.0.tar.gz` + `SHA256SUMS` (pretend they're rebuilt; in Module 13 CI will *actually* rebuild per tag).
4. Publish, then also mark `v0.9.0` as a **pre-release** in a second release — see how Forgejo badges it.
5. Compare the two platforms' Releases pages side by side: same concept, same tag-anchoring, different chrome. The *tags* would survive a forge migration; the release pages would not (remember the Lab 01 mirror).


[↑ Table of Contents](#table-of-contents)

## Part 7 — Tag hygiene

```bash
git tag -d checkpoint                       # the bookmark served its purpose
git push github --delete checkpoint 2>/dev/null || true   # only if you pushed it
git tag
```

⚠️ You deleted a *lightweight, private* tag — fine. Re-read the theory's warning before ever deleting a *published release* tag: users who fetched it keep the old one, and "two v1.0.0s" is a support nightmare. Fix forward with a new PATCH release instead.


[↑ Table of Contents](#table-of-contents)

---

## Check your understanding

1. Why is `git cat-file -t` a definitive test of tag type, and what does it print for each?
2. Your teammate pushed a release commit but the forge shows no tag. Most likely cause and fix?
3. A user reports a bug in a build stamped `v1.1.0-7-gabc1234`. What do you know immediately, and what's your first command?
4. Why should `v2.0.0` rather than `v1.10.0` follow `v1.9.x` if you removed a public API flag?
5. The release *page* with its artifacts: Git data or forge data? What's the evidence from this course?

<details>
<summary>Answers</summary>

1. It prints the actual object type the name resolves to: `commit` for lightweight (just a pointer), `tag` for annotated (a distinct tag object).
2. Tags aren't pushed by default — they pushed the branch only. `git push <remote> <tag>` or `--follow-tags` / `push.followTags true`.
3. The build is 7 commits after tag `v1.1.0`, at commit `abc1234`; start with `git log v1.1.0..abc1234 --oneline` to see exactly what those 7 commits changed.
4. Removing a flag breaks backward compatibility — SemVer reserves MAJOR for that; `v1.10.0` would promise compatibility the release doesn't keep.
5. Forge data: Lab 01's mirror carried the full Git history but no releases/PRs/issues — only what lives in Git objects travels with a clone.

</details>

[← Theory](08-tags-releases.md) · [Next module: Rewriting History →](09-rewriting-history.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
