# Lab 00 — Course Setup & Lab Environment

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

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

- `git` ≥ 2.40 and `podman` ≥ 4.4 installed (`git --version`, `podman --version`)
- A systemd user session (`systemctl --user is-system-running` should *not* error)
- A GitHub account ([sign up](https://github.com/signup) if needed)


[↑ Table of Contents](#table-of-contents)

---

## Part 1 — Configure Git (both tracks)

1. Set your identity and defaults:

   ```bash
   git config --global user.name  "<Your Name>"
   git config --global user.email "<you@example.com>"
   git config --global init.defaultBranch main
   git config --global core.editor "nano"   # or your editor of choice
   ```

2. Verify, and note which file each setting lives in:

   ```bash
   git config --list --show-origin
   ```

   ✅ You should see your four settings attributed to `~/.gitconfig`.

3. Create the course lab working area (used by *every* later lab):

   ```bash
   mkdir -p ~/git-course-labs
   ```


[↑ Table of Contents](#table-of-contents)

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


[↑ Table of Contents](#table-of-contents)

## Part 3 — Track A: GitHub

1. Open **GitHub → Settings → SSH and GPG keys → New SSH key**.
2. Title: `git-course`, key type *Authentication Key*, paste the public key, save.
3. Verify from the terminal:

   ```bash
   ssh -T git@github.com
   ```

   ✅ Expected: `Hi <username>! You've successfully authenticated, but GitHub does not provide shell access.` (The "no shell access" part is normal — answer `yes` to the host-key prompt on first connect.)


[↑ Table of Contents](#table-of-contents)

## Part 4 — Track B: bring up Forgejo

1. From the course root, install and start the lab stack:

   ```bash
   ./scripts/install.sh
   ./scripts/start.sh
   ```

   `install.sh` creates `.env`, installs the Quadlet units, creates the named volumes, and pulls the Forgejo image; `start.sh` starts the pod and waits until the forge answers on port 1920. (Every option of every script: [`scripts/README.md`](../scripts/README.md).)

2. Open **http://localhost:1920** in your browser. You should see the Forgejo landing page.

3. Click **Register** and create your admin account:
   - Username: `coursemaster` (suggested)
   - Email: any address (it's your private instance — `coursemaster@local.test` is fine)
   - Password: your choice — note it down

   💡 The first registered account on this instance automatically has administrator rights. Confirm under your avatar → **Site Administration** appears in the menu.

4. Add your SSH key: avatar → **Settings → SSH / GPG Keys → Add Key**, paste the same public key from Part 2.

5. Make the non-standard SSH port painless — append to `~/.ssh/config`:

   ```
   Host forgejo-local
       HostName localhost
       Port 1921
       User git
       IdentityFile ~/.ssh/id_ed25519
   ```

6. Verify SSH authentication to your forge:

   ```bash
   ssh -T forgejo-local
   ```

   ✅ Expected: `Hi there, coursemaster! You've successfully authenticated...`


[↑ Table of Contents](#table-of-contents)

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

4. Exercise the lifecycle scripts once so they're familiar:

   ```bash
   ./scripts/stop.sh       # forge goes down (browser: connection refused)
   ./scripts/start.sh      # forge returns — repo still there (named volume!)
   ./scripts/restart.sh    # one-step bounce
   ```


[↑ Table of Contents](#table-of-contents)

## Cleanup

Keep everything — this environment *is* the course. If you ever need a factory reset of the forge alone:

```bash
./scripts/teardown.sh --volumes   # ⚠️ destroys all Forgejo data, asks first
./scripts/install.sh && ./scripts/start.sh
```


[↑ Table of Contents](#table-of-contents)

---

## Check your understanding

1. What is the difference between Git and GitHub?
2. Where does your local forge's data live, and why does `stop.sh` not lose it?
3. Which file controls the lab's ports and Forgejo settings, and which script applies changes to it?
4. Why does the course use SSH rather than HTTPS for pushing?
5. What would `./scripts/teardown.sh` (no flags) delete — and what would it keep?

<details>
<summary>Answers</summary>

1. Git is the distributed version-control tool running on your machine; GitHub is one of many hosting platforms ("forges") built around Git repositories.
2. In the Podman **named volume** `course-git-forgejo-data`. Stopping (even removing) containers never touches the volume.
3. The repo-local `.env`; apply with `./scripts/rebuild.sh`.
4. SSH authenticates with a keypair configured once — no tokens to manage per push — and the same key works for both platforms.
5. It removes the systemd units, pod, and containers, but **keeps** the named volumes (all forge data) and the pulled images.

</details>

[← Theory](00-course-setup.md) · [Next module: Why Version Control? →](01-why-version-control.md)

[↑ Table of Contents](#table-of-contents)

---

[![License: CC BY-NC-SA 4.0](https://img.shields.io/badge/License-CC%20BY--NC--SA%204.0-lightgrey.svg)](../LICENSE.md)

*Version Control with Git — Beginner to Advanced* · © 2026 · Licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) — see [LICENSE.md](../LICENSE.md). You may share and adapt this material for non-commercial use, with attribution, under the same license.
