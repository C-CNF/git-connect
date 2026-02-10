# CNF Git Connect

> A comprehensive Git operations helper by [CNF](https://c.nf)

| | |
|---|---|
| **Project** | Git Connect |
| **Author** | [C.NF](https://c.nf) |
| **Link** | [r.c.nf/gitconnect](https://r.c.nf/gitconnect) |
| **Version** | 5.0 |
| **License** | MIT |

Interactive menus, SSH multi-account management, and 49 built-in commands for a faster, safer git workflow.

## Features

### Core Operations
- Push, pull, force push, clone, merge, rebase, cherry-pick
- Selective file staging with sensitive-file detection
- Auto-generated commit messages from staged diffs
- Conventional commit builder (feat/fix/docs/chore/refactor)

### SSH & Multi-Account
- Automatic SSH key creation and configuration (ed25519)
- Per-account SSH host entries (`git@github-USERNAME`)
- Seamless switching between multiple GitHub accounts

### Branch & Tag Management
- Branch create, switch, rename, delete (local + remote)
- Tag create, list, push, delete
- Git flow helper (feature/release/hotfix branches)

### Safety & Recovery
- Undo last commit, push, or merge via reflog
- Auto-backup branches before destructive operations
- Secret scanner (AWS keys, API tokens, private keys, GitHub tokens)
- Pre-commit hook installation for automatic secret detection
- Repository health check (large files, stale branches, broken refs)

### Collaboration
- PR/Issue helper (requires `gh` CLI)
- Changelog generator from commit history
- Co-author support with collaborator management

### Advanced
- Interactive rebase helper (squash, reword, reorder)
- Worktree and submodule management
- Bisect helper (guided binary search for bad commits)
- Patch management (create, apply, verify)
- GPG/SSH commit signing setup
- Archive and bundle creation
- Stash management
- Enhanced diff and blame viewers

### UX
- Category-based interactive menu (6 groups instead of flat list)
- Favorite/recent commands with quick actions
- Bash tab completion for all CLI commands
- Mini git graph on menu header
- Color output with terminal detection fallback
- Dry-run mode for previewing commands
- Global config file (`~/.git-connect.conf`)
- Activity logging (`~/.git-connect.log`)
- Self-update mechanism
- Config export/import for sharing between machines

## Installation

```bash
# Download the script
curl -o ~/.ssh/.git-ssh-connect.sh https://raw.githubusercontent.com/c-cnf/git-connect/main/.git-ssh-connect.sh
chmod +x ~/.ssh/.git-ssh-connect.sh

# Add alias to your shell
echo 'alias git-connect="$HOME/.ssh/.git-ssh-connect.sh"' >> ~/.bashrc

# Optional: install tab completion
curl -o ~/.git-connect-completion.bash https://raw.githubusercontent.com/c-cnf/git-connect/main/git-connect-completion.bash
echo '[ -f ~/.git-connect-completion.bash ] && source ~/.git-connect-completion.bash' >> ~/.bashrc

# Reload shell
source ~/.bashrc
```

## Usage

### Interactive Mode
```bash
git-connect
```
Launches the category menu with 6 groups: Push & Pull, Branches & Merging, History & Diff, Advanced Git, Collaboration, Tools & Settings.

### CLI Mode
```bash
git-connect push "fix login bug"     # Stage, commit, push
git-connect pull                      # Pull and merge
git-connect branch                    # Branch management
git-connect conventional              # Conventional commit builder
git-connect stats                     # Repo statistics dashboard
git-connect flow                      # Git flow helper
git-connect scan                      # Secret scanner
git-connect health                    # Repository health check
git-connect --dry-run push            # Preview without executing
git-connect help                      # Show all commands
```

### All CLI Commands
```
push, fpush, pull, clone, diff, status, branch, tag, stash, log, amend,
merge, sync, reset, ssh, ignore, config, cherry-pick, remote, conventional,
rebase, worktree, submodule, bisect, undo, backup, backups, hooks, pr,
changelog, coauthor, stats, blame, diffview, flow, clean, patch, signing,
archive, health, scan, export-config, update, help, version
```

## Configuration

Config file: `~/.git-connect.conf`

```ini
# Color output: auto | on | off
color=auto

# Default branch name
default_branch=main

# Auto-stash before pull/merge
auto_stash=false

# Dry-run mode
dry_run=false

# Activity logging
log_enabled=true

# Additional sensitive file patterns
sensitive_patterns=

# Self-update URL
update_url=https://raw.githubusercontent.com/c-cnf/git-connect/main/.git-ssh-connect.sh
```

## How It Works

git-connect uses a custom SSH host format to support multiple GitHub accounts:

```
git@github-USERNAME:USERNAME/REPO.git
```

Each account gets its own SSH key (`~/.ssh/id_ed25519_USERNAME`) and a corresponding entry in `~/.ssh/config`. The script handles key creation, config management, and remote URL setup automatically.

## Disclaimer

This software is provided as-is, without warranty of any kind. Use at your own risk. Always review commands before executing, especially destructive operations (force push, reset, clean). The dry-run mode (`--dry-run`) is recommended for previewing actions before committing to them.

The secret scanner uses pattern matching and may produce false positives or miss certain secret formats. It should not be relied upon as the sole method of secret detection.

## License

[MIT](LICENSE) — Copyright (c) 2025 [CNF](https://c.nf)

Free to use, modify, and distribute (including commercially). The only requirement is to keep the original copyright notice and license.

---

<p align="center">
  <strong>CNF Git Connect</strong> &mdash; Built by <a href="https://c.nf">CNF</a>
</p>
