#!/usr/bin/env bash
# Help text for the Nocturne installer and CLI.

usage() {
    cat <<'EOF'
Usage: ./install.sh [command] [options]
       nocturne [command] [options]

Commands:
  setup              Install packages, link configs, generate theme, install CLI (default)
  doctor             Report package, config, theme, service, and backup status
  restore [snapshot] Restore a backup snapshot (default: latest)
  uninstall          Remove Nocturne links and managed PATH blocks
  theme [command]    Show, preview, or switch the Nocturne theme
  update             Pull fast-forward updates and reapply configs idempotently
  catalog [query]    List package groups or search packages by name/description
  profile [command]  List, show, or delete saved install profiles
  prune [keep]       Rotate backup snapshots, keeping the latest N (default 10)
  help               Show this help

Setup options:
  --dry-run                 Print planned changes without applying them
  --skip-packages           Only set up dotfiles, CLI, and theme
  --wizard                  Force the interactive wizard (default on a TTY)
  --no-wizard               Disable the interactive wizard
  --packages <list>         Comma-separated catalog packages to add
  --groups <list>           Comma-separated catalog groups to add all their packages
  --components <list>       Component IDs, 'core', 'all', or 'none'
  --aur-helper <paru|yay>   AUR helper for selected AUR packages (default: paru)
  --profile <name>          Load an install profile from ~/.config/nocturne/install.conf
  --save-profile <name>     Save the final selection as an install profile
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
  ./install.sh --wizard
  ./install.sh --packages kitty,firefox --components core --dry-run
  ./install.sh --profile workstation
  ./install.sh catalog browser
  ./install.sh update
  ./install.sh restore
  ./install.sh theme set nocturne-crimson light
EOF
}
