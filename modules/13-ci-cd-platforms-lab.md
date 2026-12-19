# Lab 13 — CI/CD with Git Platforms

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](13-ci-cd-platforms.md) · [Course home](../README.md) · [Next module →](14-submodules-monorepos.md)

> **Goal:** run the same workflow on GitHub's hosted runners and on a runner **you register and operate** in your course pod; break the build and watch a required check block the merge; finish with a tag-triggered release pipeline.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — A project with a testable truth](#part-1--a-project-with-a-testable-truth)
- [Part 2 — Track A: GitHub Actions (hosted runners)](#part-2--track-a-github-actions-hosted-runners)
- [Part 3 — Track B: register and operate YOUR runner (the centerpiece)](#part-3--track-b-register-and-operate-your-runner-the-centerpiece)
- [Part 4 — Red builds and required checks](#part-4--red-builds-and-required-checks)
- [Part 5 — Tag-triggered release pipeline](#part-5--tag-triggered-release-pipeline)
- [Part 6 — Operating notes (your fleet)](#part-6--operating-notes-your-fleet)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–12 done. Runner installed: from the course repo root, run `./scripts/install.sh --with-runner` (re-run is safe). This builds the course runner image `localhost/course-git-runner` (the stock Forgejo runner plus Node.js, `curl` and `git`, which `actions/checkout` and the release step need) and installs the `course-git-runner` unit. The runner is opt-in: it never starts with the pod; you start it in Part 3.


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — A project with a testable truth

```bash
cd ~/git-course-labs
mkdir ci-lab && cd ci-lab && git init
cat > calc.sh <<'EOF'
#!/usr/bin/env bash
echo $(( $1 + $2 ))
EOF
chmod +x calc.sh
cat > test.sh <<'EOF'
#!/usr/bin/env bash
set -e
[ "$(./calc.sh 2 3)" = "5" ] || { echo "FAIL: 2+3"; exit 1; }
[ "$(./calc.sh 0 0)" = "0" ] || { echo "FAIL: 0+0"; exit 1; }
echo "all tests pass"
EOF
chmod +x test.sh
./test.sh
git add . && git commit -m "feat: calculator with tests"
```


[↑ Back to TOC](#table-of-contents)

## Part 2 — Track A: GitHub Actions (hosted runners)

1. Add the workflow:

   ```bash
   mkdir -p .github/workflows
   cat > .github/workflows/ci.yml <<'EOF'
   name: CI
   on:
     push:
       branches: [main]
     pull_request:

   jobs:
     test:
       runs-on: ubuntu-latest
       steps:
         - uses: actions/checkout@v4
         - name: Run tests
           run: ./test.sh
   EOF
   git add . && git commit -m "ci: add test workflow"
   ```

2. Publish and watch:

   ```bash
   git remote add github git@github.com:<your-username>/ci-lab.git
   git push -u github main
   ```

   On GitHub → **Actions** tab: the run appears within seconds, on a machine Microsoft owns. Click into the job → expand steps → find your `all tests pass`.


[↑ Back to TOC](#table-of-contents)

## Part 3 — Track B: register and operate YOUR runner (the centerpiece)

1. Start the runner container yourself (it is opt-in, so `start.sh` never starts it; it idles, waiting for registration — by design):

   ```bash
   systemctl --user start course-git-runner
   podman logs --tail 5 course-git-runner    # "waiting for registration"
   ```

   `podman logs` always works; `journalctl --user -u course-git-runner` shows the same lines only on hosts that keep a user journal.

2. Get a registration token: Forgejo → **Site Administration → Actions → Runners → Create new runner** (instance-wide), copy the token.

3. Register from inside the container. The runner must be running (step 1) first, or `podman exec` fails with "no container with name or ID course-git-runner". Note the instance URL is pod-internal `localhost:1920` (Forgejo listens on the same port inside the pod as on your host), and the label `local:host` declares label name `local` with the host executor:

   ```bash
   podman exec -it -w /data course-git-runner forgejo-runner register \
     --no-interactive \
     --instance http://localhost:1920 \
     --token <REGISTRATION-TOKEN> \
     --name course-runner \
     --labels local:host
   systemctl --user restart course-git-runner
   podman logs --tail 5 course-git-runner    # now polling for jobs
   ```

   With the host executor, every workflow runs inside the runner container and can read its `/data`, including the runner's registration (`/data/.runner`). That is fine for this single-user lab; never use a host-executor runner for repositories other people can push workflows to.

   Back in **Site Administration → Actions → Runners**: `course-runner` is listed **Idle**, labels `local`. You are now a CI fleet operator (fleet size: 1).

4. Create `ci-lab` on Forgejo; ensure Actions is enabled for it (repo **Settings → Units → Actions** ✓ — instance-wide enablement came from the course `.env`).

5. Add the Forgejo workflow — same dialect, runner label instead of hosted image:

   ```bash
   mkdir -p .forgejo/workflows
   sed 's/runs-on: ubuntu-latest/runs-on: local/' .github/workflows/ci.yml > .forgejo/workflows/ci.yml
   git add . && git commit -m "ci: forgejo workflow on self-hosted runner"
   git remote add forgejo forgejo-local:coursemaster/ci-lab.git
   git push -u forgejo main
   ```

6. Watch your hardware work: repo → **Actions** tab → the run executes; meanwhile:

   ```bash
   podman logs -f course-git-runner              # the job arriving and executing, live
   ```

   ✅ Same YAML, same verdict — but you can `podman exec` into the machine that ran it. GitHub will never give you that.


[↑ Back to TOC](#table-of-contents)

## Part 4 — Red builds and required checks

1. Break the code on a branch and open PRs on **both** platforms:

   ```bash
   git switch -c feature/subtract
   sed -i 's/$1 + $2/$1 - $2/' calc.sh          # Module 11's bug returns!
   git add . && git commit -m "feat: switch to subtraction (oops)"
   git push -u github feature/subtract
   git push -u forgejo feature/subtract
   ```

   Open a PR from `feature/subtract` on each platform (Lab 07 muscle memory).

2. Watch both PRs run CI and go **red** — the diff didn't lie, the tests did the convicting. Click into the failing step on each platform.

3. Make green mandatory:
   - **GitHub:** Settings → Branches → rule for `main` → *Require status checks* → select `test`.
   - **Forgejo:** Settings → Branches → rule for `main` → *Enable Status Check* → pattern `CI / test*` (Forgejo names the check `CI / test (pull_request)`: workflow name / job (event)). Set *Push* to **Enable push** (a new rule may default to *Disable push*) for this solo lab: the gate under study is the status check on PR merges, and Parts 4–5 push `main` directly.

   Revisit the PRs: merge is now **blocked**, not just shamed.

4. Fix forward and merge:

   ```bash
   sed -i 's/$1 - $2/$1 + $2/' calc.sh
   git add . && git commit -m "fix: restore addition"
   git push github feature/subtract && git push forgejo feature/subtract
   ```

   Checks rerun → green. Now merge on **one** forge only. Merging both PRs separately would create two different merge (or squash) commits, and the two `main`s would diverge. Merge the GitHub PR with **Create a merge commit**, then sync it to Forgejo:

   ```bash
   git switch main
   git pull --ff-only github main
   git push forgejo main
   git branch -d feature/subtract
   git push github --delete feature/subtract && git push forgejo --delete feature/subtract
   ```

   The Forgejo PR flips to **Merged** by itself: its commits are now on Forgejo's `main`. Both forges now have the same `main`.


[↑ Back to TOC](#table-of-contents)

## Part 5 — Tag-triggered release pipeline

1. The release workflow, both dialects at once:

   ```bash
   cat > .forgejo/workflows/release.yml <<'EOF'
   name: Release
   on:
     push:
       tags: ["v*"]
   jobs:
     release:
       runs-on: local
       steps:
         - uses: actions/checkout@v4
         - name: Build artifact
           run: |
             tar czf calc-${{ github.ref_name }}.tar.gz calc.sh
             sha256sum calc-*.tar.gz > SHA256SUMS
         - name: Publish release via API
           run: |
             curl -sf -X POST \
               -H "Authorization: token ${{ secrets.RELEASE_TOKEN }}" \
               -H "Content-Type: application/json" \
               -d "{\"tag_name\":\"${{ github.ref_name }}\",\"name\":\"${{ github.ref_name }}\",\"body\":\"Automated release\"}" \
               http://localhost:1920/api/v1/repos/coursemaster/ci-lab/releases
   EOF
   mkdir -p .github/workflows
   cat > .github/workflows/release.yml <<'EOF'
   name: Release
   on:
     push:
       tags: ["v*"]
   permissions:
     contents: write
   jobs:
     release:
       runs-on: ubuntu-latest
       steps:
         - uses: actions/checkout@v4
         - name: Build artifact
           run: |
             tar czf calc-${{ github.ref_name }}.tar.gz calc.sh
             sha256sum calc-*.tar.gz > SHA256SUMS
         - name: Publish release with artifacts
           env:
             GH_TOKEN: ${{ github.token }}
           run: gh release create "${{ github.ref_name }}" calc-*.tar.gz SHA256SUMS --title "${{ github.ref_name }}" --notes "Automated release"
   EOF
   ```

2. The Forgejo job uses a secret: Forgejo → your avatar → **Settings → Applications → Generate Token** (scope: `write:repository`). Then repo **Settings → Actions → Secrets → Add Secret** named `RELEASE_TOKEN`. (Forgejo Actions also injects an automatic per-run token, `${{ secrets.GITHUB_TOKEN }}` or `${{ forgejo.token }}`, like GitHub's. This lab uses a personal token on purpose, to practise storing a secret; swapping in the automatic token is a good follow-up experiment.)

3. Ship it:

   ```bash
   git add . && git commit -m "ci: release pipelines"
   git push github main && git push forgejo main    # GitHub may note that you, as admin, bypassed the required check
   git tag -a v1.0.0 -m "First automated release"
   git push github v1.0.0 && git push forgejo v1.0.0
   ```

4. Verify: **Releases** on both platforms — created by machines, triggered by one annotated tag. GitHub's includes the artifacts; on Forgejo, extend the API call with asset upload if you want the full parity exercise.


[↑ Back to TOC](#table-of-contents)

## Part 6 — Operating notes (your fleet)

```bash
systemctl --user status course-git-runner      # daemon health
podman logs --tail 50 course-git-runner        # recent jobs
podman exec course-git-runner forgejo-runner --version
./scripts/stop.sh && ./scripts/start.sh        # the runner survives pod bounces (registration persists on its volume)
systemctl --user start course-git-runner       # (runner stays opt-in per Module 00's design)
```


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. What three pieces of information did registration exchange, and where does the runner store its credential?
2. Why is `actions/checkout` the first step of nearly every job — what state does a job's workspace start in?
3. In what precise sense did the *required* status check change the PR's behavior in Part 4 step 3?
4. Why did the Forgejo release job authenticate with a secret while the GitHub one used `github.token`?
5. Your runner has label `local` (host executor). Name one consequence for job isolation compared to a `docker://` executor.

<details>
<summary>Answers</summary>

1. Instance URL, registration token, and the runner's name/labels; the resulting credential lands in `.runner` on the runner's data volume (which is why registration survives restarts).
2. Empty — the runner doesn't implicitly have the repo; checkout fetches the exact commit under test (detached HEAD), making the job reproducible against that snapshot.
3. Before: a red check was advisory — the merge button still worked. After: the forge refuses the merge until the named check reports success; CI became part of branch protection.
4. It didn't have to. Both platforms inject an automatic, repo-scoped token into each run (GitHub: `github.token` / `secrets.GITHUB_TOKEN`; Forgejo: `secrets.GITHUB_TOKEN` / `forgejo.token`). The Forgejo job used a personal token stored as a secret to practise the secrets workflow; it also shows the trade-off: a personal token carries *your* rights and lives until you revoke it, while the automatic token is scoped to the repo and expires with the run.
5. Consecutive jobs share the runner container's filesystem/environment (state can leak between jobs), and jobs can only use tools baked into the runner image (hence the course-built image with Node.js, `curl` and `git`); `docker://` gives each job a fresh container from any image, at the cost of container-in-container plumbing.

</details>

[← Theory](13-ci-cd-platforms.md) · [Next module: Submodules, Subtrees & Monorepos →](14-submodules-monorepos.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
