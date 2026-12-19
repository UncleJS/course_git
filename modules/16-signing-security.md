# Module 16 — Signing & Security

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) ![Git](https://img.shields.io/badge/Git-%E2%89%A52.40-F05032?logo=git&logoColor=white) ![GitHub](https://img.shields.io/badge/Track%20A-GitHub-181717?logo=github&logoColor=white) ![Forgejo](https://img.shields.io/badge/Track%20B-Forgejo%2013-FB923C?logo=forgejo&logoColor=white) ![Podman](https://img.shields.io/badge/Podman-rootless-892CA0?logo=podman&logoColor=white) ![Mermaid](https://img.shields.io/badge/Diagrams-Mermaid-FF3670?logo=mermaid&logoColor=white)

[← Previous](15-large-files-maintenance.md) · [Course home](../README.md) · [Lab](16-signing-security-lab.md) · [Next →](17-git-internals-capstone.md)

> **Level:** Advanced · **Theory time:** ~55 min · **Lab time:** ~60 min

Here's an uncomfortable fact you've been living with since Module 02: `user.name` and `user.email` are **plain config** — anyone can set them to anything. Every commit "by you" in every repo so far was taken on faith. This module replaces faith with cryptography: **signing commits and tags** (SSH-key signing — the modern, low-friction path — and GPG), **verification** locally and on both forges, plus the wider security picture: protected branches as security boundaries, secrets hygiene, and the full incident protocol for a leaked credential.

## Table of Contents

- [Learning objectives](#learning-objectives)
- [1. The forgery problem](#1-the-forgery-problem)
- [2. Signing with SSH keys (the modern default)](#2-signing-with-ssh-keys-the-modern-default)
  - [Verifying locally](#verifying-locally)
  - [SSH vs GPG — an honest comparison](#ssh-vs-gpg--an-honest-comparison)
- [3. Verified badges on the forges](#3-verified-badges-on-the-forges)
  - [What a signature proves — and doesn't](#what-a-signature-proves--and-doesnt)
- [4. Signed tags and releases](#4-signed-tags-and-releases)
- [5. Secrets hygiene — and the leak protocol](#5-secrets-hygiene--and-the-leak-protocol)
  - [When a secret lands in history anyway](#when-a-secret-lands-in-history-anyway)
- [6. The personal security baseline](#6-the-personal-security-baseline)
- [Summary](#summary)

## Learning objectives

After this module you can:

1. Demonstrate why unsigned commits are trivially forgeable.
2. Configure SSH-based commit signing end to end; know when GPG is the better pick.
3. Verify signatures locally (`log --show-signature`, `verify-commit`, allowed-signers) and get **Verified** badges on GitHub and Forgejo.
4. Sign tags and releases; explain what a signature does and does not prove.
5. Apply secrets hygiene, and execute the leak-response protocol correctly (rotate *first*).


[↑ Back to TOC](#table-of-contents)

---

## 1. The forgery problem

Try this anywhere (the lab makes you):

```bash
git config user.name "Linus Torvalds"
git config user.email "torvalds@linux-foundation.org"
git commit --allow-empty -m "Trust me"
git log -1 --format="%an <%ae>"     # Linus Torvalds <torvalds@…>
```

Git records *claims*, not *identities*. Forges add a thin layer (they link the email to a registered account's avatar — which makes impersonation look *more* convincing, not less). For solo hobby work this rarely matters. It matters enormously for: open-source supply chains ("did the maintainer really author this release?"), regulated environments (provenance requirements), and any team where a compromised laptop or token could quietly inject "plausible" commits.

A **cryptographic signature** binds the commit's exact content to a private key only you hold. Forging it requires stealing the key — not just typing a name.


[↑ Back to TOC](#table-of-contents)

## 2. Signing with SSH keys (the modern default)

Since Git 2.34, your **existing SSH key** (Module 00!) signs commits — no new tooling, no key ceremony:

```bash
git config --global gpg.format ssh
git config --global user.signingkey ~/.ssh/id_ed25519.pub
git config --global commit.gpgsign true        # sign every commit from now on
git config --global tag.gpgsign true           # and every tag (see the note below)
```

That's the entire setup. Each commit now carries a signature over its full content (tree, parents, author, message — sealed into the object). One-off usage instead: `git commit -S` / `git tag -s`.

⚠️ `tag.gpgsign true` affects **every** `git tag` you create, including the ones you meant to be lightweight: `git tag v1` now opens an editor for a message and makes a signed annotated tag. If you want lightweight tags to stay lightweight, leave this setting off and sign release tags with `git tag -s` when you need to.

### Verifying locally

Signature checking needs to know *whose* keys you trust — for SSH signing, an **allowed signers** file maps identities to public keys:

```bash
mkdir -p ~/.config/git
echo "you@example.com $(cat ~/.ssh/id_ed25519.pub)" > ~/.config/git/allowed_signers
git config --global gpg.ssh.allowedSignersFile ~/.config/git/allowed_signers

git log --show-signature -1        # "Good signature" / details
git verify-commit HEAD             # scriptable verification (exit code)
git verify-tag v1.0.0
```

### SSH vs GPG — an honest comparison

| | SSH signing | GPG signing |
|--|------------|-------------|
| Setup | you already have the key | key generation, keyservers, pinentry… |
| Trust model | flat allowed-signers list | web of trust, expiry, revocation certificates |
| Forge support | GitHub ✓, Forgejo ✓ | GitHub ✓, Forgejo ✓ |
| Best for | individuals & teams (this course's default) | orgs needing expiry/revocation policy, email signing, established GPG infrastructure |

GPG's depth (expiration dates, revocation, subkeys) is real and matters at institutional scale; for everyone else, SSH signing removes the main historical excuse for not signing at all. The flow, either way:

```mermaid
flowchart LR
    C["commit content<br/>tree+parents+author+msg"] -->|"sign with private key"| S["signature stored<br/>inside the commit object"]
    S -->|"verify"| V{"matches a key<br/>you trust?"}
    K["public key:<br/>allowed_signers (local)<br/>profile keys (forge)"] --> V
    V -->|yes| G["✓ Verified"]
    V -->|no| B["✗ unverified / bad"]
```


[↑ Back to TOC](#table-of-contents)

## 3. Verified badges on the forges

Both platforms verify signatures server-side and label commits — the social payoff that makes signing visible:

- **GitHub:** Settings → SSH and GPG keys → **New SSH key → key type: *Signing Key*** (yes — add the same key again, as a signing key; authentication and signing are separate registrations). Commits then show **Verified**; "Vigilant mode" (optional) flags *un*signed commits too.
- **Forgejo:** Settings → SSH / GPG Keys → add the SSH key — then **verify it** (Forgejo asks you to sign a challenge token with `ssh-keygen -Y sign`; the UI shows the exact command). Once verified, commits show the green checkmark.

**The email has to match too.** A forge shows **Verified** only when the key is registered on an account **and** the commit's committer email is a *verified* email address on that same account. A valid signature with an email the account doesn't own shows as unverified. So check `git config user.email` against your forge emails:

- **GitHub:** Settings → Emails lists your addresses; add the one you commit with and click the confirmation link GitHub sends.
- **Forgejo:** Settings → Account → Manage email addresses. You registered the course's Forgejo user in Lab 00, with `coursemaster@local.test` as the suggested email. The lab forge doesn't require email confirmation, so that registration address already counts as verified. Either commit with that address in your lab repos, or add your usual email there. The lab forge doesn't send mail, so an added address stays unverified until you, as the admin, activate it (Site Administration → Emails). The simplest route is to commit with your registration address.

Closing the loop with enforcement: both platforms' protected-branch rules include **require signed commits** — provenance as *law* on `main`, in the same family as Module 07's protections and Module 12's hooks. (GitHub: Rulesets; Forgejo: protection rule option.)

### What a signature proves — and doesn't

Proves: this exact content was signed by the holder of this key, and hasn't been altered since. Doesn't prove: the *code is safe*, the *author is honest*, or the *key wasn't stolen*. Signing is provenance, not endorsement. Note also the **author vs committer** distinction (Module 02): rebases and cherry-picks *re-create* commits — the new committer's signature replaces the original author's (or vanishes if the rebaser doesn't sign). Signed history pairs naturally with merge-only integration of others' work.


[↑ Back to TOC](#table-of-contents)

## 4. Signed tags and releases

Module 08 said releases get annotated tags; high-trust releases get **signed** ones:

```bash
git tag -s v2.0.0 -m "Release 2.0.0"      # signed annotated tag
git verify-tag v2.0.0
git push github v2.0.0 && git push forgejo v2.0.0
```

A signed tag is the strongest release statement Git can make: *the maintainer's key vouches for exactly this tree*. Consumers (and CI) can `verify-tag` before building; both forges display tag signatures. Pair with Module 13's tag-triggered release pipeline and the artifact checksums (`SHA256SUMS`) you already generate: signed tag → verified source; checksums → intact artifacts.


[↑ Back to TOC](#table-of-contents)

## 5. Secrets hygiene — and the leak protocol

The other half of Git security: **credentials in repositories**. Git's perfect memory (Module 15) makes a committed secret a *permanent* secret — in every clone, forever, and `log -S` (Module 11) finds it in seconds. Hygiene first:

- `.gitignore` secret files from day one (`.env` — Module 02's lab did this); commit `.env.example` placeholders instead.
- Inject secrets at runtime: CI secret stores (Module 13), environment, vaults — never YAML, never code.
- Add tripwires: a `pre-commit`/`pre-push` scanner (Module 12; tools like gitleaks run in a container per this course's host rules), plus the forge layer — GitHub **secret scanning + push protection** blocks recognizable tokens at push time.

### When a secret lands in history anyway

The protocol, in strict order — burn it in:

1. **ROTATE THE CREDENTIAL. NOW.** The moment it was pushed, assume it's harvested (public-repo scrapers find tokens in *minutes*). A revoked key in history is an artifact; a live key in history is an incident.
2. Assess exposure: which remotes, which forks/clones/CI logs, since when (`git log -S "<secret>" --all` — when did it arrive?).
3. *Then* clean history if warranted: `git filter-repo` (see Module 15) + the full Module 15 checklist (force-push, forge GC/support, **everyone re-clones**).
4. Verify eradication across *all* branches and tags (`git log -S "<secret>" --branches --tags` after the force-push; `--all` would also search remote-tracking refs and stashes that still hold the old history), forge search, and check the forge's cached views (old PR diffs!).
5. Post-mortem the *system*: why could a raw credential reach a commit at all? Fix that (tripwires, runtime injection), not just the instance.

Step 1 outranks everything: history cleanup without rotation is theater. Rotation without cleanup is *acceptable* (an inert string in history); the reverse is not.


[↑ Back to TOC](#table-of-contents)

## 6. The personal security baseline

The whole course's security posture, in one box:

- One strong SSH key per machine (Module 00), used for auth *and* signing; passphrase-protected.
- `commit.gpgsign true` + keys registered (auth + signing) on both forges → everything Verified.
- Protected `main` everywhere that matters: PRs only, required checks, no force-push, (optionally) required signatures — Modules 07/12/13/16 stacked.
- Secrets: ignored files + runtime injection + scanners; protocol memorized, rotation first.
- Tokens (forge PATs, CI tokens): minimal scope, expiry dates, treated exactly like passwords.


[↑ Back to TOC](#table-of-contents)

## Summary

- Commit identity is unauthenticated config; signatures bind content to a private key. SSH signing (2.34+): `gpg.format ssh` + `user.signingkey` + `commit.gpgsign true` — done.
- Verify via allowed-signers locally; register the key *as a signing key* on GitHub / verify it on Forgejo for **Verified** badges; protected branches can *require* signatures.
- Sign release tags (`tag -s`); consumers `verify-tag` before trusting. Rebasing re-creates commits and drops original signatures — sign-and-merge beats rebase for signed history.
- Secrets: prevent (ignore + inject + scan), and on leak: **rotate first**, assess, then rewrite history per the Module 15 checklist.

**Next:** the [Module 16 lab](16-signing-security-lab.md) — forge a commit, then make forgery impossible; earn Verified on both platforms; sign a release; and run a full leak-response drill. Then the finale: Git's internals, opened up.

[← Previous](15-large-files-maintenance.md) · [Next module: Git Internals + Capstone →](17-git-internals-capstone.md)

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
