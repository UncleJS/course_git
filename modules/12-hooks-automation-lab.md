# Lab 12 — Hooks & Automation

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](12-hooks-automation.md) · [Course home](../README.md) · [Next module →](13-ci-cd-platforms.md)

> **Goal:** write and trigger the three key client hooks; prove they're skippable; share hooks via `core.hooksPath`; then — the centerpiece — install a real `pre-receive` hook inside your Forgejo container and watch it reject a push that **no client flag can sneak past**.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — `pre-commit`: the seatbelt](#part-1--pre-commit-the-seatbelt)
- [Part 2 — `commit-msg`: message law (local edition)](#part-2--commit-msg-message-law-local-edition)
- [Part 3 — `pre-push`: the last local gate](#part-3--pre-push-the-last-local-gate)
- [Part 4 — Sharing hooks: `core.hooksPath`](#part-4--sharing-hooks-corehookspath)
- [Part 5 — Server-side law on YOUR forge (the centerpiece)](#part-5--server-side-law-on-your-forge-the-centerpiece)
- [Part 6 — `post-receive`: automation without veto](#part-6--post-receive-automation-without-veto)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–11 done. Forgejo running.


[↑ Table of Contents](#table-of-contents)

---

## Part 1 — `pre-commit`: the seatbelt

1. New playground:

   ```bash
   cd ~/git-course-labs
   mkdir hooks-lab && cd hooks-lab && git init
   echo "# Hooks lab" > README.md && git add . && git commit -m "chore: initial commit"
   ```

2. Install a pre-commit hook that blocks `console.log` and conflict markers:

   ```bash
   cat > .git/hooks/pre-commit <<'EOF'
   #!/usr/bin/env bash
   set -euo pipefail
   git diff --cached --check
   if git diff --cached --name-only --diff-filter=ACM | grep -E '\.js$' \
      | xargs -r grep -l 'console\.log'; then
       echo "✗ console.log in staged files" >&2
       exit 1
   fi
   echo "✓ pre-commit checks passed"
   EOF
   chmod +x .git/hooks/pre-commit
   ```

3. Trigger it:

   ```bash
   echo 'console.log("debug");' > app.js
   git add app.js
   git commit -m "feat: add app"        # ✗ BLOCKED
   sed -i 's/console.log("debug");/export {};/' app.js
   git add app.js
   git commit -m "feat: add app"        # ✓ passes
   ```

4. Now prove it's a seatbelt, not a wall:

   ```bash
   echo 'console.log("sneaky");' >> app.js
   git add app.js
   git commit --no-verify -m "feat: sneak debug code past the hook"
   git log --oneline -1                 # committed — hooks bind only the willing
   git reset --hard HEAD~1              # undo the crime
   ```


[↑ Table of Contents](#table-of-contents)

## Part 2 — `commit-msg`: message law (local edition)

1. ```bash
   cat > .git/hooks/commit-msg <<'EOF'
   #!/usr/bin/env bash
   pattern='^(feat|fix|docs|style|refactor|test|chore)(\(.+\))?!?: .{1,72}'
   if ! head -1 "$1" | grep -qE "$pattern"; then
       echo "✗ Use Conventional Commits: type(scope): subject" >&2
       echo "  e.g.  fix(parser): handle empty input" >&2
       exit 1
   fi
   EOF
   chmod +x .git/hooks/commit-msg
   ```

2. Test the law:

   ```bash
   echo x >> README.md && git add .
   git commit -m "fixed some stuff"             # ✗ rejected
   git commit -m "docs: clarify usage notes"    # ✓ accepted
   ```


[↑ Table of Contents](#table-of-contents)

## Part 3 — `pre-push`: the last local gate

```bash
cat > .git/hooks/pre-push <<'EOF'
#!/usr/bin/env bash
while read -r local_ref local_oid remote_ref remote_oid; do
    if [ "$remote_ref" = "refs/heads/main" ]; then
        echo "✗ pre-push: direct pushes to main are discouraged — use a branch + PR" >&2
        exit 1
    fi
done
exit 0
EOF
chmod +x .git/hooks/pre-push
```

Wire a remote and test (empty repo `hooks-lab` on Forgejo):

```bash
git remote add forgejo forgejo-local:coursemaster/hooks-lab.git
git push -u forgejo main                       # ✗ blocked by YOUR OWN hook
git switch -c feature/hooks-demo
git push -u forgejo feature/hooks-demo         # ✓ branches are fine
git switch main
git push --no-verify forgejo main              # …and again: client hooks yield to --no-verify
```


[↑ Table of Contents](#table-of-contents)

## Part 4 — Sharing hooks: `core.hooksPath`

Make the hooks part of the repo so teammates (and future-you) get them:

```bash
mkdir githooks
cp .git/hooks/pre-commit .git/hooks/commit-msg .git/hooks/pre-push githooks/
git config core.hooksPath githooks            # this machine opts in
git add githooks && git commit -m "chore: add shared git hooks"
git push forgejo feature/hooks-demo 2>/dev/null || git push --no-verify forgejo main
```

💡 Each clone runs `git config core.hooksPath githooks` once (teams put it in a `make setup` / bootstrap script). Verify yours: `git config core.hooksPath`.


[↑ Table of Contents](#table-of-contents)

## Part 5 — Server-side law on YOUR forge (the centerpiece)

You'll install a `pre-receive` hook inside the Forgejo container that enforces Conventional Commits **at the server**, then attack it with `--no-verify` and lose.

1. Write the hook locally:

   ```bash
   cat > /tmp/conventional-commits.sh <<'EOF'
   #!/usr/bin/env bash
   # pre-receive policy: every NEW commit message must be Conventional
   zero="0000000000000000000000000000000000000000"
   pattern='^(feat|fix|docs|style|refactor|test|chore)(\(.+\))?!?: .{1,72}'
   while read -r old new ref; do
       [ "$new" = "$zero" ] && continue            # deletions: not our department
       if [ "$old" = "$zero" ]; then range="$new"; else range="$old..$new"; fi
       for c in $(git rev-list "$range"); do
           subject=$(git log -1 --format=%s "$c")
           if ! echo "$subject" | grep -qE "$pattern"; then
               echo "✗ SERVER POLICY: non-conventional commit message:" >&2
               echo "    $c  $subject" >&2
               echo "  Fix locally (rebase -i, reword) and push again." >&2
               exit 1
           fi
       done
   done
   exit 0
   EOF
   ```

2. Install it into the repo's server-side `pre-receive.d/` **inside the container** (this is real ops — you're administering a Git server):

   ```bash
   podman exec course-git-forgejo mkdir -p \
     /data/git/repositories/coursemaster/hooks-lab.git/hooks/pre-receive.d
   podman cp /tmp/conventional-commits.sh \
     course-git-forgejo:/data/git/repositories/coursemaster/hooks-lab.git/hooks/pre-receive.d/conventional-commits
   podman exec course-git-forgejo chmod +x \
     /data/git/repositories/coursemaster/hooks-lab.git/hooks/pre-receive.d/conventional-commits
   podman exec course-git-forgejo chown git:git \
     /data/git/repositories/coursemaster/hooks-lab.git/hooks/pre-receive.d/conventional-commits
   ```

3. Attack:

   ```bash
   echo y >> README.md && git add .
   git commit --no-verify -m "lol whatever"       # skip the CLIENT hook…
   git push --no-verify forgejo main              # …and the client pre-push too
   ```

   ✅ **Rejected — by the server.** Read the output: your policy text arrives via the push protocol (`remote: ✗ SERVER POLICY: …`). No client flag exists that can skip it; the law runs on a machine the pusher doesn't control.

4. Comply and succeed:

   ```bash
   git commit --amend -m "docs: append lab marker"
   git push --no-verify forgejo main              # ✓ accepted — content satisfied the law
   ```

5. **Track A (GitHub) reality check:** there is no step 2 on GitHub — you cannot install `pre-receive` hooks on github.com (GitHub Enterprise Server admins can). The equivalents are Settings → Rulesets (e.g. *Require signed commits*, branch/tag protections — metadata rules) and **CI checks** for content rules like message format (next module previews this). Open a repo's Settings → Rules and compare what's expressible there with what your 20-line script just did. That difference is the whole argument for understanding self-hosted forges.


[↑ Table of Contents](#table-of-contents)

## Part 6 — `post-receive`: automation without veto

A deploy-style notification hook — fires *after* acceptance:

```bash
cat > /tmp/announce.sh <<'EOF'
#!/usr/bin/env bash
while read -r old new ref; do
    echo "📦 ${ref#refs/heads/} updated: ${old:0:7} → ${new:0:7} — deploy would start here"
done
EOF
podman cp /tmp/announce.sh course-git-forgejo:/data/git/repositories/coursemaster/hooks-lab.git/hooks/post-receive.d/announce
podman exec course-git-forgejo sh -c 'chmod +x /data/git/repositories/coursemaster/hooks-lab.git/hooks/post-receive.d/announce && chown git:git /data/git/repositories/coursemaster/hooks-lab.git/hooks/post-receive.d/announce'
echo z >> README.md && git add . && git commit -m "chore: trigger announce hook"
git push --no-verify forgejo main      # watch for the 📦 line in 'remote:' output
```


[↑ Table of Contents](#table-of-contents)

---

## Check your understanding

1. Why did `--no-verify` defeat Parts 1–3 but not Part 5?
2. Why must a `pre-commit` hook inspect `git diff --cached` rather than the working tree?
3. Your teammate clones `hooks-lab` and commits `"asdf"` successfully despite Part 4. What did they miss, and what *still* protects the repo?
4. Which server hook would you choose to reject only pushes to `refs/heads/release/*` while allowing everything else, and why might `update` fit better than `pre-receive`?
5. Where would a 10-minute test suite belong — client hook, server hook, or CI — and why?

<details>
<summary>Answers</summary>

1. `--no-verify` is a client-side flag affecting client-side hooks; the Part 5 hook runs in the Forgejo container during ref update — outside the pusher's authority entirely.
2. The commit records the index, not the working tree (Module 02); checking the working tree would validate content that isn't being committed and miss staged-only states.
3. They didn't run `git config core.hooksPath githooks` (hook config never clones). The server-side `pre-receive` policy from Part 5 still rejects their push.
4. `update` — it runs once per ref with the refname as an argument, so per-branch verdicts are natural; `pre-receive` votes on the whole push at once.
5. CI — server hooks block the push synchronously (a 10-minute push is unusable), client hooks are skippable; CI gates the *merge* (via required status checks) without freezing anyone's terminal.

</details>

[← Theory](12-hooks-automation.md) · [Next module: CI/CD with Git Platforms →](13-ci-cd-platforms.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
