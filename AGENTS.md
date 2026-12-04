# Agent guide

Rules for AI agents and contributors working in this repository.

## Status

Early setup. The folder structure exists; app code, docs and legal texts follow.
The repository is private for now and goes public once it has content.

## Rules

- **Language:** README, docs, templates and code comments in English.
- **Platform:** macOS first. Windows comes later as its own top-level folder, only on the maintainer's request.
- **Order:** fill app code and structure first. Legal texts (LICENSE, NOTICE, SECURITY, CONTRIBUTING), CI and GitHub templates follow later.
- **Clean history:** this repo starts fresh. Bring code over from older projects as plain files only, never with `git merge`, `cherry-pick` or `subtree`.
- **No website:** website code (`web/`, `website/`, `website-alt/`) never goes into this repo.
- **Commit identity:** commits use the GitHub noreply address (set in the local git config). Do not commit with a private email.
- **Never commit:** secrets (`.env`), downloaded models, audio recordings, build output. See `.gitignore`.

## Layout

See the project structure in [README.md](README.md) and the docs index in [docs/README.md](docs/README.md).
