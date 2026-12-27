# Contribution Guide

Thank you for your interest in contributing to **Nocturne**! This guide helps you get started quickly.

## Local Development Setup

Requirements:

- Niri 26.04 or newer
- Noctalia 5.x
- Bash
- Fish

```bash
git clone git@github.com:evreniel/nocturne.git
cd nocturne
```

## How to Contribute

1. Fork this repository.
2. Clone your fork and create a descriptive branch:
   ```bash
   git checkout -b feat/my-feature
   ```
3. Make your changes and commit with a clear **English** message:
   ```bash
   git add .
   git commit -m "feat: add new feature"
   ```
4. Push the branch to your fork and open a Pull Request with a clear description.

## Coding Guidelines

- **Stack**: Niri KDL configuration, Noctalia TOML configuration, Bash installer.
- **Language**: code, comments, and commit messages in English.
- **Style**: respect existing conventions and keep files focused on one concern.
- **Checks**: every item must pass locally before opening a PR.

```bash
niri validate -c stow/niri/.config/nocturne/niri/config.kdl
noctalia config validate ./stow/noctalia/.config/nocturne/noctalia/config.toml
bash -n install.sh
```

## Privacy

This repository is public. Never commit personal data: home paths, hostnames,
tokens, credentials, locations, or personal wallpapers. Use placeholders for
anything machine specific. `data/wallpapers/Ellen.png` and
`data/wallpapers/Ellen.mp4` are the shipped default assets.

## Reporting Issues

Found a bug or have a suggestion? Please create a new issue using the
[issue templates](https://github.com/evreniel/nocturne/issues/new/choose).

## Security

Vulnerabilities must never be reported through public issues. See
[SECURITY.md](.github/SECURITY.md) for the responsible disclosure process.

## Communication

Questions and discussions welcome via [GitHub Discussions](https://github.com/evreniel/nocturne/discussions).

Thank you for contributing!
