# Lab 11 — Debugging with Git

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](11-debugging-with-git.md) · [Course home](../README.md) · [Next module →](12-hooks-automation.md)

> **Goal:** generate a 40-commit history with a bug hidden in it; convict the guilty commit manually with bisect, then automatically with `bisect run`; hunt strings through time with the pickaxe; trace a function's evolution; and exhume an unreachable commit with `fsck`.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — Build a haystack with a needle](#part-1--build-a-haystack-with-a-needle)
- [Part 2 — Manual bisect](#part-2--manual-bisect)
- [Part 3 — `bisect run` — the one-liner conviction](#part-3--bisect-run--the-one-liner-conviction)
- [Part 4 — The pickaxe](#part-4--the-pickaxe)
- [Part 5 — Line and function history](#part-5--line-and-function-history)
- [Part 6 — Blame through noise](#part-6--blame-through-noise)
- [Part 7 — `fsck`: beneath the reflog](#part-7--fsck-beneath-the-reflog)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–10 done.


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — Build a haystack with a needle

Generate the history with a loop (read it first — the "bug" lands at a random-ish spot in the middle):

```bash
cd ~/git-course-labs
mkdir bisect-lab && cd bisect-lab && git init

cat > calc.sh <<'EOF'
#!/usr/bin/env bash
# adds its two arguments
echo $(( $1 + $2 ))
EOF
chmod +x calc.sh
git add . && git commit -m "calc: initial working version"

for i in $(seq 1 40); do
  echo "# tweak $i" >> notes.md
  git add notes.md
  if [ "$i" -eq 23 ]; then
    sed -i 's/$1 + $2/$1 - $2/' calc.sh        # THE BUG, smuggled in with a tweak
    git add calc.sh
  fi
  git commit -q -m "Routine maintenance $i"
done
git log --oneline | wc -l        # 41 commits
./calc.sh 2 2                    # 0 — broken! (should be 4)
```

Forget you ever saw the number 23. You're now the engineer who only knows: *it used to work*.


[↑ Back to TOC](#table-of-contents)

## Part 2 — Manual bisect

1. Confirm the endpoints:

   ```bash
   ./calc.sh 2 2                                    # broken now
   git switch --detach $(git rev-list --max-parents=0 HEAD)
   ./calc.sh 2 2                                    # 4 — the first commit was good
   git switch main
   ```

2. Hunt:

   ```bash
   git bisect start
   git bisect bad
   git bisect good $(git rev-list --max-parents=0 HEAD)
   ```

   At each stop, test and verdict:

   ```bash
   ./calc.sh 2 2        # 4 → git bisect good     0 → git bisect bad
   ```

   Count your steps — ~6 tests for 41 commits (log₂ 41 ≈ 5.4).

3. Read the conviction (`<hash> is the first bad commit` — "Routine maintenance 23"), inspect the evidence, and release the courtroom:

   ```bash
   git show <hash>                  # the diff shows + → - … case closed
   git bisect reset
   ```


[↑ Back to TOC](#table-of-contents)

## Part 3 — `bisect run` — the one-liner conviction

1. Write the predicate (exit 0 good, 1 bad, 125 unbuildable):

   ```bash
   cat > /tmp/test-calc.sh <<'EOF'
   #!/usr/bin/env bash
   [ -x ./calc.sh ] || exit 125
   [ "$(./calc.sh 2 2)" = "4" ] || exit 1
   exit 0
   EOF
   chmod +x /tmp/test-calc.sh
   ```

2. Fire and forget:

   ```bash
   git bisect start HEAD $(git rev-list --max-parents=0 HEAD)
   git bisect run /tmp/test-calc.sh
   git bisect reset
   ```

   ✅ Same verdict, zero human steps. This is why disciplined, always-buildable commits are an investment: they make your whole history machine-searchable.

3. Fix the bug properly and push the repo to both platforms (empty repos `bisect-lab`):

   ```bash
   sed -i 's/$1 - $2/$1 + $2/' calc.sh
   git add . && git commit -m "Fix subtraction typo introduced in maintenance 23

   Found via git bisect run: calc.sh returned a-b instead of a+b."
   git remote add github  git@github.com:<your-username>/bisect-lab.git
   git remote add forgejo forgejo-local:coursemaster/bisect-lab.git
   git push -u github main && git push forgejo main
   ```


[↑ Back to TOC](#table-of-contents)

## Part 4 — The pickaxe

1. When did subtraction *enter* and *leave* the codebase?

   ```bash
   git log -S '$1 - $2' --oneline           # two commits: the bug arriving, the fix removing it
   ```

2. `-S` vs `-G` — feel the difference. Make a commit that merely *moves* a line (the comment goes below the code):

   ```bash
   printf '#!/usr/bin/env bash\necho $(( $1 + $2 ))\n# adds its two arguments\n' > calc.sh
   git diff                                        # "-# adds its two arguments" … "+# adds its two arguments"
   git add . && git commit -m "Shuffle comments"
   git log -S '# adds its two arguments' --oneline # only the initial commit: the count in calc.sh didn't change
   git log -G 'adds its two' --oneline             # the initial commit AND "Shuffle comments": the diff has -/+ lines matching
   ```

   (Pick the moved line from `git diff`: Git shows the *comment* moving past the `echo` line, not the other way round, so the comment is what `-G` can see.)

3. Leak-hunt drill across all branches:

   ```bash
   git switch -c old-experiment
   echo "token=ghp_FAKE123" > leak.txt && git add . && git commit -m "wip"
   git rm leak.txt && git commit -m "remove"
   git switch main
   git log -S "ghp_FAKE123" --all --oneline       # finds it on the OTHER branch, both commits
   git branch -D old-experiment                   # (the objects survive — fsck would still find them)
   ```


[↑ Back to TOC](#table-of-contents)

## Part 5 — Line and function history

```bash
git log -L '/^echo/,+1:calc.sh'        # every change ever made to the echo line
```

The range is resolved against the **current** file, then traced back through history. Read the output bottom-up: the original addition, the sabotage (maintenance 23), the fix — each as a patch with its commit. The shuffle is *not* there: that commit moved the comment, not this line. (`git log -L 3,3:calc.sh` would follow today's line 3 — now the comment — which is why a regex range is safer than a line number.) For real codebases, the function form (`git log -L :funcName:file.js`) does this per function.


[↑ Back to TOC](#table-of-contents)

## Part 6 — Blame through noise

1. Create a "reformat everything" noise commit, then see through it:

   ```bash
   sed -i 's/^/  /' notes.md && sed -i 's/^  //' notes.md   # touch everything, change nothing meaningful
   sed -i '1s/$/ /' notes.md                                  # one real whitespace change to commit
   git add . && git commit -m "Reformat notes"
   git blame notes.md | head -3              # the reformat commit dominates line 1
   git blame -w notes.md | head -3           # -w sees through whitespace to the real authors
   ```

2. Make it permanent and forge-visible:

   ```bash
   git log -1 --format=%H >> .git-blame-ignore-revs
   git config blame.ignoreRevsFile .git-blame-ignore-revs
   git add . && git commit -m "Add blame ignore file"
   git push github main && git push forgejo main
   ```

   **Track A / Track B:** open `notes.md` → Blame in both UIs — GitHub and Forgejo both honor `.git-blame-ignore-revs`, hiding the noise commit from the annotations.


[↑ Back to TOC](#table-of-contents)

## Part 7 — `fsck`: beneath the reflog

```bash
echo "never committed, only staged" > ghost.txt
git add ghost.txt                          # writes a blob object…
git rm --cached ghost.txt && rm ghost.txt  # …then abandons it
git fsck --lost-found                      # "dangling blob …"
git show <blob-hash>                       # your "lost" content, exhumed
```

💡 Also try `git fsck --lost-found` after the whole lab — the deleted `old-experiment` branch's commits appear as dangling commits. Nothing committed truly dies until GC.


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. Roughly how many bisect steps would a 10,000-commit range need?
2. In `bisect run`, why must an unbuildable commit exit 125 rather than 1?
3. A commit moved a function without changing it. Which finds that commit — `-S funcName` or `-G funcName` — (a) if the function moved within the same file, (b) if it moved to another file?
4. What does `.git-blame-ignore-revs` change, and where besides your CLI does it take effect?
5. Why could `fsck` find the staged-but-never-committed `ghost.txt` content?

<details>
<summary>Answers</summary>

1. ~⌈log₂ 10000⌉ = 14 tests.
2. Exit 1 would label the commit *bad*, corrupting the search; 125 tells bisect "untestable — pick a neighbor instead".
3. (a) Only `-G`: the patch has `-`/`+` lines containing the name, but the occurrence count *in that file* is unchanged, so `-S` stays silent — exactly the Part 4 shuffle. (b) Both: `-G` matches the patch lines, and `-S` compares counts per file, so one file losing an occurrence and another gaining one counts as a change for each.
4. Blame skips the listed commits and attributes lines to the changes beneath them; GitHub's and Forgejo's blame views honor the same file.
5. `git add` writes the content into the object database as a blob immediately; un-staging abandons the object but doesn't delete it, so fsck finds it dangling.

</details>

[← Theory](11-debugging-with-git.md) · [Next module: Hooks & Automation →](12-hooks-automation.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
