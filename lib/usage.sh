#!/usr/bin/env bash
# Help text for the Nocturne installer and CLI.

usage() {
    cat <<'EOF'
Usage: ./install.sh [command] [options]
       nocturne [command] [options]

Commands:
  setup              Install fixed packages, copy configs, generate theme, install CLI (default)
  doctor             Report package, config, theme, service, and backup status
  restore [snapshot] Restore a backup snapshot (default: latest)
  uninstall          Remove Nocturne managed files and legacy links
  theme [command]    Show, preview, or switch the Nocturne theme
  update             Pull fast-forward updates and reapply configs idempotently
  profile [command]  List, show, or delete saved install profiles
  prune [keep]       Rotate backup snapshots, keeping the latest N (default 10)
  help               Show this help

Setup options:
  --dry-run                 Print planned changes without applying them
  --skip-packages           Only set up dotfiles, CLI, and theme
  --profile <name>          Load backup retention from ~/.config/nocturne/install.conf
  --save-profile <name>     Save backup retention as an install profile
  --backup-retention <n>    Keep the latest n backup snapshots (default: 10)
  -h, --help                Show this help

Theme commands:
  ./install.sh theme [show]
  ./install.sh theme list
  ./install.sh theme preview [profile] [mode]
  ./install.sh theme set <profile> [mode]
  ./install.sh theme mode <dark|light|auto>

Examples:
  ./install.sh
  ./install.sh --dry-run
  ./install.sh --backup-retention 20
  ./install.sh --profile workstation
  ./install.sh update
  ./install.sh restore
  ./install.sh theme set nocturne-crimson light
EOF
}
