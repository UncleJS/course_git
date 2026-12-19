# Lab 14 — Submodules, Subtrees & Monorepos

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](14-submodules-monorepos.md) · [Course home](../README.md) · [Next module →](15-large-files-maintenance.md)

> **Goal:** wire a real superproject↔library pair through the full submodule lifecycle (including the two classic traps, triggered deliberately), do the same composition with subtree, and feel the three big-repo clone modes with your own timings.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — A library and its consumer](#part-1--a-library-and-its-consumer)
- [Part 2 — The submodule lifecycle](#part-2--the-submodule-lifecycle)
- [Part 3 — The same composition, subtree-style](#part-3--the-same-composition-subtree-style)
- [Part 4 — Big-repo survival drills](#part-4--big-repo-survival-drills)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–13 done. The `hellogitworld` mirror from Lab 01 (for Part 4).
- `git subtree` available (Part 3): check with `git subtree -h`. On Fedora/RHEL it is a separate package (`git-subtree`); Debian/Ubuntu ship it with `git`.


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — A library and its consumer

1. The library, hosted on your forge (create empty repo `libgreet` on Forgejo first):

   ```bash
   cd ~/git-course-labs
   mkdir libgreet && cd libgreet && git init
   cat > greet.sh <<'EOF'
   #!/usr/bin/env bash
   greet() { echo "Hello, $1!"; }
   EOF
   git add . && git commit -m "libgreet v1"
   git tag -a v1.0.0 -m "1.0.0"
   git remote add origin forgejo-local:coursemaster/libgreet.git
   git push -u origin main --follow-tags
   ```

2. The consumer app (create empty `superapp` on **both** platforms):

   ```bash
   cd ~/git-course-labs
   mkdir superapp && cd superapp && git init
   cat > app.sh <<'EOF'
   #!/usr/bin/env bash
   . vendor/libgreet/greet.sh
   greet "world"
   EOF
   chmod +x app.sh
   git add . && git commit -m "App skeleton"
   git remote add github  git@github.com:<your-username>/superapp.git
   git remote add forgejo forgejo-local:coursemaster/superapp.git
   ```


[↑ Back to TOC](#table-of-contents)

## Part 2 — The submodule lifecycle

1. Add the pin:

   ```bash
   git submodule add forgejo-local:coursemaster/libgreet.git vendor/libgreet
   git status                      # .gitmodules + vendor/libgreet staged
   cat .gitmodules                 # the committed URL+path record
   git commit -m "Add libgreet as submodule"
   ./app.sh                        # Hello, world!
   git push -u github main && git push -u forgejo main
   ```

   💡 Note for Track A: GitHub renders the submodule as a link — but the *URL points at your Forgejo*, which github.com can't resolve. A perfect illustration that the pin records *your* infrastructure. (Public projects use URLs all consumers can reach.)

2. Inspect the pin model:

   ```bash
   git submodule status                       # " <hash> vendor/libgreet (v1.0.0)"
   cd vendor/libgreet && git status           # "On branch main" — `add` made an ordinary clone
   cd ../..
   git submodule update                       # check out exactly the pinned commit
   git -C vendor/libgreet status              # "HEAD detached at …" — the pin model, by design
   git ls-tree HEAD vendor                    # mode 160000 "commit" — the gitlink entry
   ```

3. **Trap #1 — the empty clone.** Clone the superproject fresh and watch the submodule *not* arrive:

   ```bash
   cd ~/git-course-labs
   git clone forgejo-local:coursemaster/superapp.git superapp-clone
   cd superapp-clone
   ls vendor/libgreet/                        # EMPTY
   ./app.sh                                   # fails — no greet.sh
   git submodule update --init --recursive    # the incantation
   ./app.sh                                   # works
   cd .. && rm -rf superapp-clone
   ```

   (Re-clone once more with `git clone --recurse-submodules …` to see the one-step version, if you like.)

4. Upgrade the dependency — release libgreet v2, then bump the pin *deliberately*:

   ```bash
   cd ~/git-course-labs/libgreet
   sed -i 's/Hello/Greetings/' greet.sh
   git add . && git commit -m "libgreet v2 wording" && git tag -a v2.0.0 -m "2.0.0"
   git push --follow-tags

   cd ~/git-course-labs/superapp
   cd vendor/libgreet && git fetch && git checkout v2.0.0 && cd ../..
   git status                                  # "modified: vendor/libgreet (new commits)"
   git diff --submodule=log                    # the inner commits the bump brings
   git add vendor/libgreet
   git commit -m "Bump libgreet to v2.0.0"
   git push github main && git push forgejo main
   ./app.sh                                    # Greetings, world!
   ```

5. **Trap #2 — the unpushed inner commit.** Fix a bug *inside* the submodule and "forget" to push it:

   ```bash
   cd vendor/libgreet
   git switch -c hotfix          # from the current HEAD (v2.0.0); NOT `… hotfix main`: local main is still v1, which would silently downgrade the pin
   echo '# hotfix note' >> greet.sh
   git add . && git commit -m "Inner hotfix"
   cd ../..
   git add vendor/libgreet && git commit -m "Pin inner hotfix"
   git push github main      # superproject pushed; inner commit exists ONLY on your disk
   ```

   Simulate a teammate who clones from GitHub (where you just pushed the new pin). The submodule URL sends them to libgreet on your Forgejo, which has never seen the hotfix commit:

   ```bash
   cd ~/git-course-labs
   git clone git@github.com:<your-username>/superapp.git teammate-view
   cd teammate-view && git submodule update --init 2>&1 | tail -2
   # fatal: remote error: upload-pack: not our ref <hash>
   # fatal: Fetched in submodule path 'vendor/libgreet', but it did not contain <hash>. ...
   cd .. && rm -rf teammate-view
   ```

   The superproject is fine; the pin points at a ghost.

   Repair properly:

   ```bash
   cd ~/git-course-labs/superapp/vendor/libgreet
   git push origin hotfix                      # publish the inner commit FIRST
   cd ../../
   git config push.recurseSubmodules on-demand # never forget again
   git push forgejo main
   ```


[↑ Back to TOC](#table-of-contents)

## Part 3 — The same composition, subtree-style

1. A second consumer, absorbing rather than pinning (create empty `superapp-subtree` on Forgejo):

   ```bash
   cd ~/git-course-labs
   mkdir superapp-subtree && cd superapp-subtree && git init
   echo "# Subtree variant" > README.md && git add . && git commit -m "Skeleton"
   git subtree add --prefix vendor/libgreet forgejo-local:coursemaster/libgreet.git main --squash
   git log --oneline            # two extra commits: the squash + the merge
   ls vendor/libgreet           # real files, not a gitlink
   ```

2. The consumer experience — the whole point:

   ```bash
   git remote add origin forgejo-local:coursemaster/superapp-subtree.git
   git push -u origin main
   cd .. && git clone forgejo-local:coursemaster/superapp-subtree.git subtree-clone
   ls subtree-clone/vendor/libgreet      # PRESENT — no flags, no incantations, just files
   rm -rf subtree-clone
   ```

3. Take an upstream update. First give libgreet something new to take:

   ```bash
   cd ~/git-course-labs/libgreet
   echo 'farewell() { echo "Goodbye, $1!"; }' >> greet.sh
   git commit -am "libgreet: add farewell" && git push

   cd ~/git-course-labs/superapp-subtree
   git subtree pull --prefix vendor/libgreet forgejo-local:coursemaster/libgreet.git main --squash
   git log --oneline | head -3
   grep farewell vendor/libgreet/greet.sh   # the update arrived as ordinary files
   git push
   ```

   Compare mentally with Part 2 step 4: maintainer-side this is heavier (merge-ish), consumer-side it's invisible. That's the trade.


[↑ Back to TOC](#table-of-contents)

## Part 4 — Big-repo survival drills

Use the `hellogitworld` mirror (any repo works; sizes here are tiny, so focus on *behavior* — the mechanics are identical at 10 GB).

1. **Three clone modes, compared:**

   ```bash
   cd ~/git-course-labs
   git clone forgejo-local:coursemaster/hellogitworld.git full-clone
   git clone --depth 1 forgejo-local:coursemaster/hellogitworld.git shallow-clone
   git clone --filter=blob:none forgejo-local:coursemaster/hellogitworld.git partial-clone

   for d in full-clone shallow-clone partial-clone; do
     printf '%-15s objects: %s   log-depth: %s\n' "$d" \
       "$(cd $d && git count-objects -v | grep in-pack | cut -d' ' -f2)" \
       "$(cd $d && git log --oneline 2>/dev/null | wc -l)"
   done
   ```

   Read the table: shallow truncates *history* (log-depth 1); partial keeps the **full graph** with fewer objects (blobs arrive lazily — run `git log -p -1` inside `partial-clone` and watch it fetch).

2. **Sparse-checkout** — materialize only part of a working tree:

   ```bash
   cd full-clone
   git sparse-checkout set src
   ls                                   # only src/ (+ root files) remain on disk
   git log --oneline -- . | head -3     # history of EVERYTHING still queryable
   git sparse-checkout disable && cd ..
   rm -rf full-clone shallow-clone partial-clone
   ```


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. What exactly does the superproject commit when a submodule is bumped — and what does it *never* contain?
2. Explain Trap #2's failure precisely: which repo lacked what, and why did `git push` of the superproject succeed anyway?
3. Why is the submodule's detached HEAD a feature rather than a bug?
4. A small utility library should be usable by teammates who "just clone and build", with no Git knowledge. Submodule or subtree, and why?
5. Which clone mode keeps `git bisect` fully functional while drastically cutting initial download — and why does the other small option break it?

<details>
<summary>Answers</summary>

1. A new gitlink (the dependency's exact commit hash) at the submodule path, plus `.gitmodules` for URL/path. It never contains the dependency's history or content.
2. The library's repo on the forge lacked the inner hotfix commit (it existed only locally); the superproject push succeeded because it only pushes the *pin* — a 40-char hash needs no validation that the referenced commit is reachable elsewhere.
3. The superproject pins a *commit*, not a branch; checking out exactly that commit (detached) is the only state that honors the pin. A branch checkout could silently drift from what the superproject recorded.
4. Subtree — consumers get ordinary files with zero extra steps; the maintainer alone pays the sync cost.
5. `--filter=blob:none` (partial clone): the full commit graph is present, so bisect can walk it, fetching blobs only for the commits it checks out. `--depth 1` deletes the graph below the tip, leaving bisect nothing to search.

</details>

[← Theory](14-submodules-monorepos.md) · [Next module: Large Files & Maintenance →](15-large-files-maintenance.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
