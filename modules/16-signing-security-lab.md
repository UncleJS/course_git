# Lab 16 — Signing & Security

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Theory](16-signing-security.md) · [Course home](../README.md) · [Next module →](17-git-internals-capstone.md)

> **Goal:** forge a commit (to feel the problem), configure SSH signing, verify locally and earn **Verified** badges on both platforms, require signatures on a protected branch, sign a release tag, and execute a complete leak-response drill — rotation first.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Part 1 — Commit forgery in 30 seconds](#part-1--commit-forgery-in-30-seconds)
- [Part 2 — Turn on SSH signing](#part-2--turn-on-ssh-signing)
- [Part 3 — Verified badges on both platforms](#part-3--verified-badges-on-both-platforms)
- [Part 4 — A signed release](#part-4--a-signed-release)
- [Part 5 — The leak drill (full protocol)](#part-5--the-leak-drill-full-protocol)
- [Check your understanding](#check-your-understanding)

## Prerequisites

- Labs 00–15 done. Git ≥ 2.34 (`git --version`).


[↑ Back to TOC](#table-of-contents)

---

## Part 1 — Commit forgery in 30 seconds

```bash
cd ~/git-course-labs
mkdir signing-lab && cd signing-lab && git init
git config user.name "Linus Torvalds"
git config user.email "torvalds@linux-foundation.org"
git commit --allow-empty -m "Pulled from my private tree"
git log -1 --format="%an <%ae> — %s"
```

Identity, asserted — not authenticated. Restore yourself (local config overrides global; remove the lie):

```bash
git config --unset user.name
git config --unset user.email
git log -1 --format="%an"        # still Linus — commits are immutable; only NEW commits get your global identity
```


[↑ Back to TOC](#table-of-contents)

## Part 2 — Turn on SSH signing

1. Configure (global — all repos from now on):

   ```bash
   git config --global gpg.format ssh
   git config --global user.signingkey ~/.ssh/id_ed25519.pub
   git config --global commit.gpgsign true
   git config --global tag.gpgsign true
   ```

2. Make your first signed commit and look at it:

   ```bash
   echo "signed era begins" > README.md
   git add . && git commit -m "docs: first signed commit"
   git cat-file commit HEAD | head -12     # see the gpgsig block embedded IN the object
   ```

3. Teach your machine to *verify* (trust your own key):

   ```bash
   mkdir -p ~/.config/git
   echo "$(git config user.email 2>/dev/null || git config --global user.email) $(cat ~/.ssh/id_ed25519.pub)" > ~/.config/git/allowed_signers
   git config --global gpg.ssh.allowedSignersFile ~/.config/git/allowed_signers
   git log --show-signature -1             # "Good "git" signature…"
   git verify-commit HEAD && echo "verified ✓"
   ```


[↑ Back to TOC](#table-of-contents)

## Part 3 — Verified badges on both platforms

⚠️ **The forged commit is intentional.** Pushing this repo publishes Part 1's commit, which claims to be by Linus Torvalds. On GitHub, his real profile may even appear as its author, which is exactly the point of Part 1. Create the GitHub repo as **private** so the fake commit isn't public, and delete the repo when you finish the module.

Before you look for badges, check that your commit email is one each forge has verified: a forge shows **Verified** only when the key *and* the committer email belong to the same account (theory §3).

```bash
git log -1 --format='%ce'      # the committer email of your signed commit
```

- **GitHub:** that address must appear under Settings → Emails as verified.
- **Forgejo:** it must be your account's email (the one you registered with in Lab 00, e.g. `coursemaster@local.test`), or an address you added and activated under Settings → Account. If it isn't, set `git config user.email` in this repo to the registration address, make a new signed commit (`git commit --allow-empty -S -m "chore: signed with forge email"`), and add a matching line to `~/.config/git/allowed_signers`.

1. Create `signing-lab` (empty, **private** on GitHub) on both platforms and push:

   ```bash
   git remote add github  git@github.com:<your-username>/signing-lab.git
   git remote add forgejo forgejo-local:coursemaster/signing-lab.git
   git push -u github main && git push forgejo main
   ```

2. **Track A (GitHub):** Settings → SSH and GPG keys → **New SSH key** → Key type: **Signing Key** → paste the *same* public key you use for auth. Reload the repo's commit list: your signed commit shows **Verified**. (The forged Part 1 commit shows no badge, yet carries Linus's name; honesty in badges.) No badge on your own commit? The committer email is almost always the cause: see the check at the top of this part.

3. **Track B (Forgejo):** Settings → SSH / GPG Keys → your key → **Verify**. Forgejo displays a token and the exact command shape; it looks like:

   ```bash
   echo -n '<TOKEN-FROM-UI>' | ssh-keygen -Y sign -n gitea -f ~/.ssh/id_ed25519
   ```

   Paste the resulting signature block into the UI. Commit list now shows the green **checkmark** on signed commits whose committer email belongs to your Forgejo account.

4. Make signatures *law*: Forgejo → repo **Settings → Branches → rule for `main`** → set *Push* to **Enable push** (a new rule may default to *Disable push*, which would reject pushes for the wrong reason) and tick **Require signed commits**. Then test the law; the push must be rejected only because the commit is unsigned:

   ```bash
   git -c commit.gpgsign=false commit --allow-empty -m "chore: unsigned interloper"
   git push forgejo main          # ✗ rejected — provenance enforced server-side
   git reset --hard HEAD~1
   ```

   **Track A:** the same rule lives in GitHub Rulesets (*Require signed commits*) — enable it on a repo of yours if you have one to spare and repeat.


[↑ Back to TOC](#table-of-contents)

## Part 4 — A signed release

```bash
echo 'echo "v1"' > tool.sh && git add . && git commit -m "feat: tool v1"
git tag -s v1.0.0 -m "Release 1.0.0 — first signed release"
git verify-tag v1.0.0                       # your key vouches for this exact tree
git push github main --follow-tags
git push forgejo main --follow-tags
```

On both platforms, open the tag/release: signature details displayed. A consumer (or CI step — Module 13) can now `git verify-tag v1.0.0` before building. That's a supply chain getting honest.


[↑ Back to TOC](#table-of-contents)

## Part 5 — The leak drill (full protocol)

Stage a realistic incident: a token lands in history *and gets pushed*.

1. The accident:

   ```bash
   cat > deploy.sh <<'EOF'
   #!/usr/bin/env bash
   API_TOKEN="cgt_FAKEc0ursetoken1234567890abcdef"
   curl -H "Authorization: token $API_TOKEN" https://api.example.com/deploy
   EOF
   git add . && git commit -m "feat: deploy script"
   git push github main && git push forgejo main      # …and now it's published. Clock is ticking.
   ```

   💡 The token uses a made-up `cgt_` ("course git token") prefix on purpose. A string shaped like a real GitHub token (`ghp_…`) can trip GitHub's **push protection**, which would block this push before the drill starts. Real leaks use real formats; the protocol is the same.

2. **Step 1 — ROTATE.** Simulated here, but say it out loud and write it down: *the token is revoked; a new one is issued and stored in the CI secret store (Lab 13), never in code.* Only now do you touch Git.

3. **Step 2 — assess exposure:**

   ```bash
   git log -S "cgt_FAKE" --all --oneline     # one commit; both remotes have it; no forks (your forge: check!)
   ```

4. **Step 3 — fix forward AND clean.** First the correct code:

   ```bash
   cat > deploy.sh <<'EOF'
   #!/usr/bin/env bash
   : "${API_TOKEN:?set API_TOKEN in the environment / CI secrets}"
   curl -H "Authorization: token $API_TOKEN" https://api.example.com/deploy
   EOF
   git add . && git commit -m "fix: read deploy token from environment"
   ```

   Then the history rewrite. This is a *shared* repo in real life — freeze + announce (Module 15 checklist). Here, with the bloat-lab muscle memory, use the blunt-but-portable tool since the leak is at a known recent depth: an interactive rebase to expunge the token from the offending commit —

   ```bash
   git rebase -i HEAD~2      # mark the "feat: deploy script" commit: edit
   # at the stop: rewrite deploy.sh to the env-var version, then:
   git add deploy.sh && git commit --amend --no-edit
   git rebase --continue     # stops: "The previous cherry-pick is now empty"
   git rebase --skip         # drop the now-empty "fix:" commit
   ```

   Why the stop? The amended "feat: deploy script" commit already contains the env-var version, so replaying "fix: read deploy token from environment" changes nothing: the commit *became empty*. An interactive rebase stops on such a commit and asks; `git rebase --skip` drops it, which is what you want, because its change now lives in the amended commit. (A non-interactive rebase drops it silently.) If you'd rather keep a record, `git commit --allow-empty` keeps it as an empty commit.

   Don't verify with `git log -S … --all` yet: `--all` also searches the remote-tracking refs (`github/main`, `forgejo/main`), which still point at the leaked commit until you force-push. Check only your own branches and tags:

   ```bash
   git log -S "cgt_FAKE" --branches --tags --oneline   # empty locally ✓
   ```

   (At real scale / older leaks: `git filter-repo --replace-text` in a container. Same checklist either way.)

5. **Step 4 — force-publish and verify eradication:**

   ```bash
   Part 3 protected `main` on Forgejo, and a protected branch rejects force-pushes. That's Module 07 working: lift the rule briefly, as admin, with intent (Settings → Branches → rule for `main`), run the pushes, then restore it.

   ```bash
   git push --force-with-lease github main
   git push --force-with-lease forgejo main
   git log -S "cgt_FAKE" --all --oneline         # empty now: the remote-tracking refs moved too ✓
   ```

   Verify on both platforms: search the repo for `cgt_FAKE` in the UI; check the commit list; remember forge caches (old PR diffs) — on your Forgejo, as admin, you control those too.

6. **Step 5 — post-mortem the system.** Install the tripwire so this class of accident dies:

   ```bash
   cat > .git/hooks/pre-commit <<'EOF'
   #!/usr/bin/env bash
   if git diff --cached | grep -qE '(ghp|cgt)_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}'; then
       echo "✗ possible credential in staged changes — use env vars / CI secrets" >&2
       exit 1
   fi
   EOF
   chmod +x .git/hooks/pre-commit
   echo 'API_TOKEN="cgt_FAKEtripwiretest12345678901234"' > oops.sh
   git add oops.sh && git commit -m "test"     # ✗ blocked — tripwire works
   git restore --staged oops.sh && rm oops.sh
   ```

   💡 GitHub adds a platform layer: **Settings → Code security → Push protection** blocks recognizable live tokens server-side. Forgejo policy lives in your hands — Module 12's `pre-receive` could host the same regex as instance law.


[↑ Back to TOC](#table-of-contents)

---

## Check your understanding

1. Why did Part 1's forgery succeed, and what specifically would have exposed it in a signing-enforced repo?
2. What does the `gpgsig` block inside the commit object cover — and why does rebasing a signed commit invalidate the original signature?
3. On GitHub you added the *same* SSH key twice. Why?
4. In the leak drill, justify the protocol's ordering: why rotate before cleaning history rather than after?
5. After the rewrite, a teammate's old clone still contains the token commit. What two instructions do they need?

<details>
<summary>Answers</summary>

1. Author/committer fields are unauthenticated config. With required signatures, the commit would carry no signature from a key registered to the claimed identity — unverified at best, rejected at the protected branch at worst.
2. The signature covers the entire commit content: tree, parents, author/committer lines, message. Rebase creates a *new* commit (new parent → new content), so the old signature can't apply; the rebaser must re-sign.
3. GitHub treats authentication keys and signing keys as separate registrations; the same keypair can serve both roles but must be added under each type.
4. The credential's exposure began at push; harvesting happens in minutes and is outside your control. History cleanup controls *your* copies only — rotation kills the credential's value everywhere at once.
5. Re-clone (not pull — old clones can resurrect the old history by pushing), and treat the leaked token as dead (it was rotated; they should never use or re-commit it).

</details>

[← Theory](16-signing-security.md) · [Next module: Git Internals + Capstone →](17-git-internals-capstone.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
