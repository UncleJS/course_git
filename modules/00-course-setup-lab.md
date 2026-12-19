# Lab 00 — Course Setup & Lab Environment

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](00-course-setup.md) · [Course home](../README.md) · [Next module →](01-why-version-control.md)

> **Goal:** a fully working lab: Git configured, the local Forgejo forge running, and SSH authentication to **both** GitHub and Forgejo verified.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — Configure Git (both tracks)](#part-1--configure-git-both-tracks)
- [Part 2 — Generate your SSH key (both tracks)](#part-2--generate-your-ssh-key-both-tracks)
- [Part 3 — Track A: GitHub](#part-3--track-a-github)
- [Part 4 — Track B: bring up Forgejo](#part-4--track-b-bring-up-forgejo)
- [Part 5 — End-to-end smoke test](#part-5--end-to-end-smoke-test)
- [Cleanup](#cleanup)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- `git` ≥ 2.40 and `podman` ≥ 5.0 installed (`git --version`, `podman --version`)
- A systemd user session (`systemctl --user show-environment` should print your environment, not an error)
- A GitHub account ([sign up](https://github.com/signup) if needed)
- A Linux shell. The labs assume Linux with GNU tools; in particular `sed -i 's/…/…/' file` is GNU syntax (on macOS/BSD use `sed -i '' …` or install GNU sed).


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — Configure Git (both tracks)

1. Set your identity and defaults:

   ```bash
   git config --global user.name  "<Your Name>"
   git config --global user.email "<you@example.com>"
   git config --global init.defaultBranch main
   git config --global core.editor "nano"   # or your editor of choice
   git config --global pull.rebase true     # how `git pull` reconciles diverged branches — Module 06 explains why
   ```

2. Verify, and note which file each setting lives in:

   ```bash
   git config --list --show-origin
   ```

   ✅ You should see your five settings attributed to `~/.gitconfig`.

3. Create the course lab working area (used by *every* later lab):

   ```bash
   mkdir -p ~/git-course-labs
   ```


[↑ Back to TOC](#table-of-contents)

## Part 2 — Generate your SSH key (both tracks)

1. Generate an Ed25519 keypair (accept the default path; a passphrase is recommended):

   ```bash
   ssh-keygen -t ed25519 -C "git-course"
   ```

2. Display the **public** key — you'll paste this into both platforms:

   ```bash
   cat ~/.ssh/id_ed25519.pub
   ```

   ⚠️ Only ever share the `.pub` file. The private key (`~/.ssh/id_ed25519`) never leaves your machine.


[↑ Back to TOC](#table-of-contents)

## Part 3 — Track A: GitHub

1. Open **GitHub → Settings → SSH and GPG keys → New SSH key**.
2. Title: `git-course`, key type *Authentication Key*, paste the public key, save.
3. Verify from the terminal:

   ```bash
   ssh -T git@github.com
   ```

   ✅ Expected: `Hi <username>! You've successfully authenticated, but GitHub does not provide shell access.` (The "no shell access" part is normal — answer `yes` to the host-key prompt on first connect.)


[↑ Back to TOC](#table-of-contents)

## Part 4 — Track B: bring up Forgejo

1. Clone this course repository (if you haven't already) and change into it. Every `./scripts/…` command in the course is run from this directory, the *course root*:

   ```bash
   git clone https://github.com/UncleJS/course_git.git ~/course_git
   cd ~/course_git
   ```

   💡 The course root is deliberately *outside* `~/git-course-labs`: the course checkout holds the scripts, the lab area holds your practice repos.

2. From the course root, install and start the lab stack:

   ```bash
   ./scripts/install.sh
   ./scripts/start.sh
   ```

   `install.sh` creates `.env`, installs the Quadlet units, creates the named volumes, and pulls the Forgejo image; `start.sh` starts the pod and waits until the forge answers on port 1920. (Every option of every script: [`scripts/README.md`](../scripts/README.md).)

   The forge's ports are published on `127.0.0.1` only, so it is reachable from this machine but not from your network. The Actions runner is *not* installed yet; Module 13 adds it with `./scripts/install.sh --with-runner`.

3. Open **http://localhost:1920** in your browser. You should see the Forgejo landing page.

4. Click **Register** and create your admin account:
   - Username: `coursemaster` (suggested)
   - Email: any address (it's your private instance — `coursemaster@local.test` is fine)
   - Password: your choice — note it down

   💡 The first registered account on this instance automatically has administrator rights. Confirm under your avatar → **Site Administration** appears in the menu.

5. Add your SSH key: avatar → **Settings → SSH / GPG Keys → Add Key**, paste the same public key from Part 2.

6. Make the non-standard SSH port painless — append to `~/.ssh/config`:

   ```
   Host forgejo-local
       HostName localhost
       Port 1921
       User git
       IdentityFile ~/.ssh/id_ed25519
   ```

7. Verify SSH authentication to your forge:

   ```bash
   ssh -T forgejo-local
   ```

   ✅ Expected: `Hi there, coursemaster! You've successfully authenticated...`


[↑ Back to TOC](#table-of-contents)

## Part 5 — End-to-end smoke test

Prove the whole pipeline with a throwaway repository on each platform.

1. Create a local repo with one commit:

   ```bash
   cd ~/git-course-labs
   mkdir smoke-test && cd smoke-test
   git init
   echo "# Smoke test" > README.md
   git add README.md
   git commit -m "Initial commit"
   ```

2. **Track A (GitHub):** create an empty repo named `smoke-test` on GitHub (no README, no license — completely empty), then:

   ```bash
   git remote add github git@github.com:<your-username>/smoke-test.git
   git push -u github main
   ```

   ✅ Refresh the GitHub page — your README is there.

3. **Track B (Forgejo):** on http://localhost:1920 click **＋ → New Repository**, name it `smoke-test`, leave *Initialize repository* unchecked, create. Then:

   ```bash
   git remote add forgejo forgejo-local:coursemaster/smoke-test.git
   git push -u forgejo main
   ```

   ✅ Refresh the Forgejo page — same README, your own server. Notice the repo now has **two remotes** (`git remote -v`) — a theme Module 06 develops fully.

4. Exercise the lifecycle scripts once so they're familiar. The scripts live in the course checkout, not in `smoke-test`, so change directory first:

   ```bash
   cd ~/course_git         # the course root from Part 4 (adjust if you cloned elsewhere)
   ./scripts/stop.sh       # forge goes down (browser: connection refused)
   ./scripts/start.sh      # forge returns — repo still there (named volume!)
   ./scripts/restart.sh    # one-step bounce
   ```


[↑ Back to TOC](#table-of-contents)

## Cleanup

Keep everything — this environment *is* the course. If you ever need a factory reset of the forge alone, run this from the course root:

```bash
cd ~/course_git
./scripts/uninstall.sh --purge    # ⚠️ destroys all Forgejo data (volumes), asks first
./scripts/install.sh && ./scripts/start.sh
```

To remove the lab from your machine completely, add `--remove-quadlets` (also deletes the unit files from `~/.config/containers/systemd/`): `./scripts/uninstall.sh --purge --remove-quadlets`.


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. What is the difference between Git and GitHub?
2. Where does your local forge's data live, and why does `stop.sh` not lose it?
3. Which file controls the lab's ports and Forgejo settings, and which script applies changes to it?
4. Why does the course use SSH rather than HTTPS for pushing?
5. What would `./scripts/uninstall.sh` (no flags) delete — and what would it keep?

<details>
<summary>Answers</summary>

1. Git is the distributed version-control tool running on your machine; GitHub is one of many hosting platforms ("forges") built around Git repositories.
2. In the Podman **named volume** `course-git-forgejo-data`. Stopping (even removing) containers never touches the volume.
3. The repo-local `.env`; apply with `./scripts/rebuild.sh`.
4. SSH authenticates with a keypair configured once — no tokens to manage per push — and the same key works for both platforms.
5. It stops the services and removes the pod, the containers and the images, but **keeps** the named volumes (all forge data) and the Quadlet unit files. `--purge` also deletes the volumes; `--remove-quadlets` also deletes the unit files.

</details>

[← Theory](00-course-setup.md) · [Next module: Why Version Control? →](01-why-version-control.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
