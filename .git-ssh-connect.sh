#!/bin/bash

# ================================================================
#   CNF Git Connect  v5.0
#   https://c.nf
#   Copyright (c) 2025 CNF (c.nf) — MIT License
# ================================================================
# A comprehensive Git operations helper by CNF.
# - Push / pull / force push / clone / merge / rebase / cherry-pick
# - Branch, tag, stash, worktree, and submodule management
# - Selective staging with sensitive-file detection
# - Conventional commits, interactive rebase, git flow
# - Undo/backup, hooks manager, PR/issue helper, changelog, co-authors
# - Repo stats, blame viewer, enhanced diff, secret scanner, health check
# - Category menus, favorites, bash completion, config export/import
# - Multi-account SSH key management with auto-detection
# - CLI + interactive mode with dry-run support
# ================================================================

set -euo pipefail

# ================================
# Color & formatting helpers
# ================================
if [ -t 1 ] && command -v tput &>/dev/null && [ "$(tput colors 2>/dev/null || echo 0)" -ge 8 ]; then
    COLOR_ENABLED=true
else
    COLOR_ENABLED=false
fi

_c_reset=""  _c_red=""  _c_green=""  _c_yellow=""  _c_blue=""  _c_cyan=""  _c_bold=""  _c_dim=""
if $COLOR_ENABLED; then
    _c_reset=$'\033[0m'
    _c_red=$'\033[0;31m'
    _c_green=$'\033[0;32m'
    _c_yellow=$'\033[0;33m'
    _c_blue=$'\033[0;34m'
    _c_cyan=$'\033[0;36m'
    _c_bold=$'\033[1m'
    _c_dim=$'\033[2m'
fi

msg_success() { echo "${_c_green}✓ $*${_c_reset}"; }
msg_error()   { echo "${_c_red}✗ $*${_c_reset}"; }
msg_warn()    { echo "${_c_yellow}⚠  $*${_c_reset}"; }
msg_info()    { echo "${_c_blue}ℹ  $*${_c_reset}"; }
msg_header()  {
    echo ""
    echo "${_c_bold}${_c_cyan}═══════════════════════════════════════════════${_c_reset}"
    echo "${_c_bold}${_c_cyan}  $*${_c_reset}"
    echo "${_c_bold}${_c_cyan}═══════════════════════════════════════════════${_c_reset}"
}
msg_dim()     { echo "${_c_dim}$*${_c_reset}"; }
msg_bold()    { echo "${_c_bold}$*${_c_reset}"; }
msg_line()    { echo "${_c_dim}───────────────────────────────────────────────${_c_reset}"; }

show_banner() {
    echo ""
    echo "${_c_bold}${_c_cyan}  ┌─────────────────────────────────────────┐${_c_reset}"
    echo "${_c_bold}${_c_cyan}  │${_c_reset}   ${_c_bold}CNF Git Connect${_c_reset}  ${_c_dim}v${VERSION}${_c_reset}                 ${_c_bold}${_c_cyan}│${_c_reset}"
    echo "${_c_bold}${_c_cyan}  │${_c_reset}                                         ${_c_bold}${_c_cyan}│${_c_reset}"
    echo "${_c_bold}${_c_cyan}  │${_c_reset}   ${_c_dim}Project${_c_reset}  ${_c_bold}Git Connect${_c_reset}                  ${_c_bold}${_c_cyan}│${_c_reset}"
    echo "${_c_bold}${_c_cyan}  │${_c_reset}   ${_c_dim}Author${_c_reset}   ${_c_bold}C.NF${_c_reset}                         ${_c_bold}${_c_cyan}│${_c_reset}"
    echo "${_c_bold}${_c_cyan}  │${_c_reset}   ${_c_dim}Link${_c_reset}     ${_c_cyan}r.c.nf/gitconnect${_c_reset}            ${_c_bold}${_c_cyan}│${_c_reset}"
    echo "${_c_bold}${_c_cyan}  └─────────────────────────────────────────┘${_c_reset}"
}

# ================================
# Activity logging
# ================================
LOG_FILE="$HOME/.git-connect.log"
log_action() {
    local action="$1"
    local detail="${2:-}"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$(pwd)] $action${detail:+ — $detail}" >> "$LOG_FILE"
}

# ================================
# Global variables
# ================================
CURRENT_DIR=$(pwd)
DIR_NAME=$(basename "$CURRENT_DIR")
CACHE_FILE=".git-connect"
SSH_CONFIG="$HOME/.ssh/config"
SSH_DIR="$HOME/.ssh"
VERSION="5.0"
CONFIG_FILE="$HOME/.git-connect.conf"
DRY_RUN=false

# ================================
# Global config file support
# ================================
# Default config values
CONF_COLOR="auto"
CONF_DEFAULT_BRANCH="main"
CONF_AUTO_STASH="false"
CONF_DRY_RUN="false"
CONF_LOG_ENABLED="true"
CONF_SENSITIVE_PATTERNS=""
CONF_UPDATE_URL=""

load_config() {
    if [ -f "$CONFIG_FILE" ]; then
        while IFS='=' read -r key value; do
            key=$(echo "$key" | tr -d ' ')
            value=$(echo "$value" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
            case "$key" in
                color) CONF_COLOR="$value" ;;
                default_branch) CONF_DEFAULT_BRANCH="$value" ;;
                auto_stash) CONF_AUTO_STASH="$value" ;;
                dry_run) CONF_DRY_RUN="$value" ;;
                log_enabled) CONF_LOG_ENABLED="$value" ;;
                sensitive_patterns) CONF_SENSITIVE_PATTERNS="$value" ;;
                update_url) CONF_UPDATE_URL="$value" ;;
                \#*|"") ;; # skip comments and blank lines
            esac
        done < "$CONFIG_FILE"
    fi

    # Apply color setting from config
    if [ "$CONF_COLOR" = "off" ] || [ "$CONF_COLOR" = "false" ]; then
        COLOR_ENABLED=false
        _c_reset=""  _c_red=""  _c_green=""  _c_yellow=""  _c_blue=""  _c_cyan=""  _c_bold=""  _c_dim=""
    elif [ "$CONF_COLOR" = "on" ] || [ "$CONF_COLOR" = "true" ]; then
        COLOR_ENABLED=true
        _c_reset=$'\033[0m'; _c_red=$'\033[0;31m'; _c_green=$'\033[0;32m'
        _c_yellow=$'\033[0;33m'; _c_blue=$'\033[0;34m'; _c_cyan=$'\033[0;36m'
        _c_bold=$'\033[1m'; _c_dim=$'\033[2m'
    fi
    # "auto" keeps the terminal detection from above

    # Apply dry-run from config (CLI flag --dry-run can override later)
    if [ "$CONF_DRY_RUN" = "true" ]; then
        DRY_RUN=true
    fi

    # Override log behavior
    if [ "$CONF_LOG_ENABLED" = "false" ]; then
        # Redefine log_action to no-op
        log_action() { :; }
    fi
}

create_default_config() {
    cat > "$CONFIG_FILE" << 'CONF'
# git-connect configuration file
# ================================

# Color output: auto | on | off
color=auto

# Default branch name for new repos
default_branch=main

# Automatically stash before pull/merge: true | false
auto_stash=false

# Dry-run mode (preview commands without executing): true | false
dry_run=false

# Activity logging: true | false
log_enabled=true

# Additional sensitive file patterns (comma-separated, added to built-in list)
# Example: sensitive_patterns=*.secret,my-credentials.json
sensitive_patterns=

# Self-update: raw URL to the latest script version
# Example: update_url=https://raw.githubusercontent.com/USER/REPO/main/.git-ssh-connect.sh
update_url=
CONF
    msg_success "Created config file at $CONFIG_FILE"
}

config_management() {
    msg_header "Configuration"
    echo ""

    if [ -f "$CONFIG_FILE" ]; then
        msg_bold "Current settings ($CONFIG_FILE):"
        msg_line
        while IFS= read -r line; do
            case "$line" in
                \#*|"") msg_dim "$line" ;;
                *) echo "  ${_c_cyan}${line%%=*}${_c_reset} = ${_c_bold}${line#*=}${_c_reset}" ;;
            esac
        done < "$CONFIG_FILE"
        msg_line
    else
        msg_info "No config file found."
    fi

    echo ""
    echo "  1) Create / reset config file with defaults"
    echo "  2) Toggle color output"
    echo "  3) Toggle dry-run mode"
    echo "  4) Toggle auto-stash"
    echo "  5) Toggle activity logging"
    echo "  6) Set default branch name"
    echo "  7) Edit sensitive patterns"
    echo "  8) Open config in editor"
    echo "  9) Back"
    echo ""
    read -rp "Choose (1-9): " CFG_OPT

    case $CFG_OPT in
        1)
            create_default_config
            load_config
            ;;
        2)
            if [ ! -f "$CONFIG_FILE" ]; then create_default_config; fi
            case "$CONF_COLOR" in
                auto) _toggle_config "color" "on" ;;
                on)   _toggle_config "color" "off" ;;
                off)  _toggle_config "color" "auto" ;;
            esac
            load_config
            msg_success "Color set to: $(grep '^color=' "$CONFIG_FILE" | cut -d= -f2)"
            ;;
        3)
            if [ ! -f "$CONFIG_FILE" ]; then create_default_config; fi
            if [ "$CONF_DRY_RUN" = "true" ]; then
                _toggle_config "dry_run" "false"
            else
                _toggle_config "dry_run" "true"
            fi
            load_config
            msg_success "Dry-run: $CONF_DRY_RUN"
            ;;
        4)
            if [ ! -f "$CONFIG_FILE" ]; then create_default_config; fi
            if [ "$CONF_AUTO_STASH" = "true" ]; then
                _toggle_config "auto_stash" "false"
            else
                _toggle_config "auto_stash" "true"
            fi
            load_config
            msg_success "Auto-stash: $CONF_AUTO_STASH"
            ;;
        5)
            if [ ! -f "$CONFIG_FILE" ]; then create_default_config; fi
            if [ "$CONF_LOG_ENABLED" = "true" ]; then
                _toggle_config "log_enabled" "false"
            else
                _toggle_config "log_enabled" "true"
            fi
            load_config
            msg_success "Logging: $CONF_LOG_ENABLED"
            ;;
        6)
            read -rp "Default branch name (current: $CONF_DEFAULT_BRANCH): " NEW_DEF
            if [ -n "$NEW_DEF" ]; then
                if [ ! -f "$CONFIG_FILE" ]; then create_default_config; fi
                _toggle_config "default_branch" "$NEW_DEF"
                load_config
                msg_success "Default branch: $CONF_DEFAULT_BRANCH"
            fi
            ;;
        7)
            msg_info "Current extra patterns: ${CONF_SENSITIVE_PATTERNS:-<none>}"
            read -rp "Enter comma-separated patterns (e.g. *.secret,my-creds.json): " NEW_PAT
            if [ ! -f "$CONFIG_FILE" ]; then create_default_config; fi
            _toggle_config "sensitive_patterns" "$NEW_PAT"
            load_config
            msg_success "Sensitive patterns updated"
            ;;
        8)
            if [ ! -f "$CONFIG_FILE" ]; then create_default_config; fi
            local editor="${EDITOR:-vi}"
            "$editor" "$CONFIG_FILE"
            load_config
            msg_success "Config reloaded"
            ;;
        9) return ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# Helper: update a key=value in config file
_toggle_config() {
    local key="$1" value="$2"
    if grep -q "^${key}=" "$CONFIG_FILE" 2>/dev/null; then
        sed -i "s|^${key}=.*|${key}=${value}|" "$CONFIG_FILE"
    else
        echo "${key}=${value}" >> "$CONFIG_FILE"
    fi
}

# Load config at startup
load_config

# ================================
# Dry-run wrapper
# ================================
# Use: run_git <git args...>
# In dry-run mode, prints the command instead of executing.
# Only wrap commands that modify state (push, pull, commit, reset, etc.)
run_git() {
    if $DRY_RUN; then
        echo "  ${_c_dim}[DRY-RUN]${_c_reset} git $*"
        return 0
    fi
    git "$@"
}

# Auto add current directory to safe directories
git config --global --add safe.directory "$CURRENT_DIR" 2>/dev/null || true

# ================================
# Sensitive file patterns
# ================================
SENSITIVE_PATTERNS=('.env' '.env.*' '*.pem' '*.key' '*.p12' '*.pfx' 'credentials*' '*secret*' '*password*' 'id_rsa*' 'id_ed25519*' '*.keystore' '.htpasswd' 'wp-config.php')

# Append extra patterns from config
if [ -n "$CONF_SENSITIVE_PATTERNS" ]; then
    IFS=',' read -ra EXTRA_PATS <<< "$CONF_SENSITIVE_PATTERNS"
    SENSITIVE_PATTERNS+=("${EXTRA_PATS[@]}")
fi

check_sensitive_file() {
    local file="$1"
    local basename
    basename=$(basename "$file")
    for pattern in "${SENSITIVE_PATTERNS[@]}"; do
        # shellcheck disable=SC2254
        case "$basename" in
            $pattern) return 0 ;;
        esac
    done
    return 1
}

# ================================
# Save credentials to cache file
# ================================
save_credentials() {
    echo "USERNAME=$1" > "$CACHE_FILE"
    echo "EMAIL=$2" >> "$CACHE_FILE"
    echo "REPO_NAME=$3" >> "$CACHE_FILE"

    if [ -d .git ] && [ -f .git/info/exclude ]; then
        if ! grep -q "^$CACHE_FILE$" .git/info/exclude; then
            echo "$CACHE_FILE" >> .git/info/exclude
        fi
    fi
}

# ================================
# Selective file staging
# ================================
selective_stage() {
    local changed_files
    changed_files=$(git status --porcelain 2>/dev/null | awk '{print $2}')

    if [ -z "$changed_files" ]; then
        msg_info "No changes to stage."
        return 1
    fi

    msg_header "Stage Files"
    echo ""
    echo "Changed files:"
    echo ""

    local i=0
    local files=()
    local sensitive_found=false
    while IFS= read -r file; do
        i=$((i + 1))
        files+=("$file")
        local status_char
        status_char=$(git status --porcelain "$file" 2>/dev/null | cut -c1-2)
        local marker=""
        if check_sensitive_file "$file"; then
            marker=" ${_c_red}[SENSITIVE]${_c_reset}"
            sensitive_found=true
        fi
        echo "  ${_c_bold}$i)${_c_reset} [$status_char] $file$marker"
    done <<< "$changed_files"

    echo ""
    if $sensitive_found; then
        msg_warn "Sensitive files detected! Review carefully before staging."
        echo ""
    fi

    echo "Options:"
    echo "  ${_c_bold}a)${_c_reset} Stage all files"
    echo "  ${_c_bold}s)${_c_reset} Stage all except sensitive files"
    echo "  ${_c_bold}1,3,5)${_c_reset} Stage specific files (comma-separated numbers)"
    echo "  ${_c_bold}c)${_c_reset} Cancel"
    read -rp "Choose: " STAGE_OPT

    case "$STAGE_OPT" in
        a|A)
            git add .
            msg_success "All files staged"
            ;;
        s|S)
            for file in "${files[@]}"; do
                if ! check_sensitive_file "$file"; then
                    git add "$file"
                else
                    msg_warn "Skipped sensitive file: $file"
                fi
            done
            msg_success "Non-sensitive files staged"
            ;;
        c|C)
            echo "Cancelled."
            return 1
            ;;
        *)
            # Parse comma-separated numbers
            IFS=',' read -ra SELECTIONS <<< "$STAGE_OPT"
            local staged_count=0
            for sel in "${SELECTIONS[@]}"; do
                sel=$(echo "$sel" | tr -d ' ')
                if [[ "$sel" =~ ^[0-9]+$ ]] && [ "$sel" -ge 1 ] && [ "$sel" -le "${#files[@]}" ]; then
                    local idx=$((sel - 1))
                    local file="${files[$idx]}"
                    if check_sensitive_file "$file"; then
                        msg_warn "Staging sensitive file: $file"
                        read -rp "  Are you sure? (y/n): " CONFIRM_SENS
                        if [[ ! "$CONFIRM_SENS" =~ ^[yY]$ ]]; then
                            msg_info "Skipped $file"
                            continue
                        fi
                    fi
                    git add "$file"
                    staged_count=$((staged_count + 1))
                else
                    msg_warn "Invalid selection: $sel"
                fi
            done
            if [ "$staged_count" -gt 0 ]; then
                msg_success "$staged_count file(s) staged"
            else
                msg_error "No files staged"
                return 1
            fi
            ;;
    esac
    return 0
}

# ================================
# SSH Key Management Functions
# ================================
check_ssh_config() {
    local username="$1"
    local host_name="github-$username"
    [ -f "$SSH_CONFIG" ] && grep -q "^Host $host_name$" "$SSH_CONFIG" 2>/dev/null
}

get_ssh_identity_file() {
    local username="$1"
    local host_name="github-$username"
    if [ -f "$SSH_CONFIG" ]; then
        awk -v host="$host_name" '
            $1 == "Host" && $2 == host { found=1; next }
            $1 == "Host" && found { exit }
            found && $1 == "IdentityFile" { print $2; exit }
        ' "$SSH_CONFIG"
    fi
}

test_ssh_connection() {
    local username="$1"
    local host_name="github-$username"

    msg_info "Testing SSH connection to $host_name..."
    local output
    output=$(ssh -T -o BatchMode=yes -o ConnectTimeout=10 "git@$host_name" 2>&1) || true

    if echo "$output" | grep -q "successfully authenticated"; then
        msg_success "SSH connection successful!"
        return 0
    elif echo "$output" | grep -q "Permission denied"; then
        msg_error "SSH authentication failed"
        return 1
    elif echo "$output" | grep -q "Could not resolve hostname"; then
        msg_error "Host '$host_name' not found in SSH config"
        return 1
    else
        if echo "$output" | grep -qi "github"; then
            msg_success "SSH connection appears to work"
            return 0
        fi
        msg_error "SSH connection failed: $output"
        return 1
    fi
}

list_ssh_configs() {
    msg_header "Existing GitHub SSH Configurations"

    if [ ! -f "$SSH_CONFIG" ]; then
        msg_warn "No SSH config file found at $SSH_CONFIG"
        return
    fi

    echo ""
    echo "Host entries for GitHub:"
    echo ""
    awk -v green="$_c_green" -v dim="$_c_dim" -v reset="$_c_reset" '
        /^Host github-/ {
            host = $2
            printf "  %s•%s %s\n", green, reset, host
        }
        /IdentityFile/ && host {
            printf "    %sKey: %s%s\n", dim, $2, reset
            host = ""
        }
    ' "$SSH_CONFIG"
    echo ""
}

setup_ssh_key() {
    local username="${1:-}"
    local email="${2:-}"

    msg_header "SSH Key Setup for GitHub"

    if [ -f "$SSH_CONFIG" ] && grep -q "^Host github-" "$SSH_CONFIG"; then
        echo ""
        msg_dim "Existing GitHub SSH configurations:"
        grep -A2 "^Host github-" "$SSH_CONFIG" | head -20
        echo ""
    fi

    if [ -z "$username" ]; then read -rp "Enter GitHub username: " username; fi
    if [ -z "$email" ]; then read -rp "Enter email for SSH key: " email; fi

    local host_name="github-$username"
    local key_file="$SSH_DIR/id_ed25519_$username"

    if check_ssh_config "$username"; then
        local existing_key
        existing_key=$(get_ssh_identity_file "$username")
        echo ""
        msg_warn "SSH config for '$host_name' already exists!"
        echo "   Identity file: $existing_key"
        echo ""
        echo "  1) Test existing connection"
        echo "  2) Replace with new key"
        echo "  3) Cancel"
        read -rp "Choose (1/2/3): " EXIST_OPT
        case $EXIST_OPT in
            1) test_ssh_connection "$username"; return $? ;;
            2) echo "Will create new key and update config..." ;;
            *) echo "Cancelled."; return 1 ;;
        esac
    fi

    if [ ! -d "$SSH_DIR" ]; then
        mkdir -p "$SSH_DIR"
        chmod 700 "$SSH_DIR"
        msg_success "Created $SSH_DIR"
    fi

    if [ -f "$key_file" ]; then
        echo ""
        msg_warn "Key file already exists: $key_file"
        echo "  1) Use existing key"
        echo "  2) Generate new key (will overwrite)"
        echo "  3) Use different filename"
        echo "  4) Cancel"
        read -rp "Choose (1/2/3/4): " KEY_OPT
        case $KEY_OPT in
            1) echo "Using existing key..." ;;
            2)
                echo "Generating new key (overwriting existing)..."
                rm -f "$key_file" "$key_file.pub"
                ssh-keygen -t ed25519 -C "$email" -f "$key_file" -N ""
                msg_success "New SSH key generated"
                ;;
            3)
                read -rp "Enter custom key filename (without path): " custom_name
                key_file="$SSH_DIR/$custom_name"
                if [ -f "$key_file" ]; then
                    msg_error "That file also exists. Aborting."
                    return 1
                fi
                ssh-keygen -t ed25519 -C "$email" -f "$key_file" -N ""
                msg_success "SSH key generated at $key_file"
                ;;
            *) echo "Cancelled."; return 1 ;;
        esac
    else
        echo ""
        msg_info "Generating new ED25519 SSH key..."
        echo "Key will be saved to: $key_file"
        echo ""
        read -rp "Add passphrase? (recommended for security) (y/n): " USE_PASS
        if [[ "$USE_PASS" =~ ^[yY]$ ]]; then
            ssh-keygen -t ed25519 -C "$email" -f "$key_file"
        else
            ssh-keygen -t ed25519 -C "$email" -f "$key_file" -N ""
        fi
        msg_success "SSH key generated"
    fi

    chmod 600 "$key_file"
    chmod 644 "$key_file.pub" 2>/dev/null || true

    echo ""
    msg_info "Updating SSH config..."

    if [ ! -f "$SSH_CONFIG" ]; then
        touch "$SSH_CONFIG"
        chmod 600 "$SSH_CONFIG"
    fi

    if grep -q "^Host $host_name$" "$SSH_CONFIG"; then
        awk -v host="$host_name" '
            $1 == "Host" && $2 == host { skip=1; next }
            $1 == "Host" && skip { skip=0 }
            !skip { print }
        ' "$SSH_CONFIG" > "$SSH_CONFIG.tmp"
        mv "$SSH_CONFIG.tmp" "$SSH_CONFIG"
    fi

    {
        echo ""
        echo "Host $host_name"
        echo "    HostName github.com"
        echo "    User git"
        echo "    IdentityFile $key_file"
    } >> "$SSH_CONFIG"

    msg_success "SSH config updated"

    echo ""
    msg_info "Adding key to SSH agent..."
    eval "$(ssh-agent -s)" >/dev/null 2>&1 || true
    ssh-add "$key_file" 2>/dev/null || msg_dim "Note: Could not add key to agent (may need passphrase)"

    echo ""
    msg_header "PUBLIC KEY - Add this to GitHub"
    echo ""
    echo "Go to: ${_c_bold}https://github.com/settings/keys${_c_reset}"
    echo "Click 'New SSH key' and paste this:"
    echo ""
    msg_line
    cat "$key_file.pub"
    msg_line
    echo ""

    if command -v xclip &>/dev/null; then
        read -rp "Copy to clipboard? (y/n): " COPY
        if [[ "$COPY" =~ ^[yY]$ ]]; then
            cat "$key_file.pub" | xclip -selection clipboard
            msg_success "Copied to clipboard!"
        fi
    elif command -v pbcopy &>/dev/null; then
        read -rp "Copy to clipboard? (y/n): " COPY
        if [[ "$COPY" =~ ^[yY]$ ]]; then
            cat "$key_file.pub" | pbcopy
            msg_success "Copied to clipboard!"
        fi
    elif command -v clip.exe &>/dev/null; then
        read -rp "Copy to clipboard? (y/n): " COPY
        if [[ "$COPY" =~ ^[yY]$ ]]; then
            cat "$key_file.pub" | clip.exe
            msg_success "Copied to clipboard!"
        fi
    fi

    echo ""
    read -rp "Press Enter after adding the key to GitHub to test connection..."
    test_ssh_connection "$username"
    log_action "SSH_SETUP" "username=$username"
    return 0
}

ensure_ssh_setup() {
    local username="$1"
    local email="${2:-}"

    if ! check_ssh_config "$username"; then
        echo ""
        msg_warn "No SSH configuration found for 'github-$username'"
        echo ""
        echo "  1) Set up SSH key now"
        echo "  2) Continue anyway (may fail)"
        echo "  3) Cancel"
        read -rp "Choose (1/2/3): " SSH_OPT
        case $SSH_OPT in
            1) setup_ssh_key "$username" "$email"; return $? ;;
            2) msg_info "Continuing without SSH setup..."; return 0 ;;
            *) echo "Cancelled."; return 1 ;;
        esac
    fi

    local identity_file
    identity_file=$(get_ssh_identity_file "$username")
    local expanded_key="${identity_file/#\~/$HOME}"

    if [ ! -f "$expanded_key" ]; then
        echo ""
        msg_warn "SSH config exists but key file not found!"
        echo "   Expected: $identity_file"
        echo ""
        echo "  1) Create new SSH key"
        echo "  2) Continue anyway"
        echo "  3) Cancel"
        read -rp "Choose (1/2/3): " KEY_MISSING_OPT
        case $KEY_MISSING_OPT in
            1) setup_ssh_key "$username" "$email"; return $? ;;
            2) return 0 ;;
            *) return 1 ;;
        esac
    fi
    return 0
}

ssh_management_menu() {
    msg_header "SSH Key Management"
    echo ""
    echo "  1) List existing SSH configurations"
    echo "  2) Set up new SSH key for GitHub account"
    echo "  3) Test SSH connection for a username"
    echo "  4) View public key for a username"
    echo "  5) Remove SSH configuration for a username"
    echo "  6) Back"
    echo ""
    read -rp "Choose option (1-6): " SSH_MENU_OPT

    case $SSH_MENU_OPT in
        1) list_ssh_configs ;;
        2) setup_ssh_key ;;
        3)
            read -rp "Enter GitHub username to test: " TEST_USER
            test_ssh_connection "$TEST_USER"
            ;;
        4)
            read -rp "Enter GitHub username: " VIEW_USER
            local key_path
            key_path=$(get_ssh_identity_file "$VIEW_USER")
            if [ -n "$key_path" ]; then
                local expanded="${key_path/#\~/$HOME}"
                if [ -f "$expanded.pub" ]; then
                    echo ""
                    msg_bold "Public key for github-$VIEW_USER:"
                    msg_line
                    cat "$expanded.pub"
                    msg_line
                else
                    msg_error "Public key file not found: $expanded.pub"
                fi
            else
                msg_error "No SSH config found for github-$VIEW_USER"
            fi
            ;;
        5)
            read -rp "Enter GitHub username to remove: " REMOVE_USER
            local host_name="github-$REMOVE_USER"
            if ! grep -q "^Host $host_name$" "$SSH_CONFIG" 2>/dev/null; then
                msg_error "No config found for $host_name"
                return
            fi
            msg_warn "This will remove the SSH config entry for $host_name"
            read -rp "Also delete the key files? (y/n): " DEL_KEYS
            read -rp "Type 'REMOVE' to confirm: " CONFIRM
            if [ "$CONFIRM" = "REMOVE" ]; then
                local key_to_delete
                key_to_delete=$(get_ssh_identity_file "$REMOVE_USER")
                key_to_delete="${key_to_delete/#\~/$HOME}"
                awk -v host="$host_name" '
                    $1 == "Host" && $2 == host { skip=1; next }
                    $1 == "Host" && skip { skip=0 }
                    !skip { print }
                ' "$SSH_CONFIG" > "$SSH_CONFIG.tmp"
                mv "$SSH_CONFIG.tmp" "$SSH_CONFIG"
                msg_success "Config entry removed"
                if [[ "$DEL_KEYS" =~ ^[yY]$ ]] && [ -n "$key_to_delete" ]; then
                    rm -f "$key_to_delete" "$key_to_delete.pub"
                    msg_success "Key files deleted"
                fi
                log_action "SSH_REMOVE" "username=$REMOVE_USER"
            else
                echo "Cancelled."
            fi
            ;;
        6) return ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# ================================
# Branch management
# ================================
branch_management() {
    msg_header "Branch Management"

    local current
    current=$(git branch --show-current 2>/dev/null || echo "")

    echo ""
    echo "  Current branch: ${_c_bold}${current:-<no commits>}${_c_reset}"
    echo ""
    echo "  1) List local branches"
    echo "  2) List remote branches"
    echo "  3) Create new branch"
    echo "  4) Switch to branch"
    echo "  5) Rename current branch"
    echo "  6) Delete a branch"
    echo "  7) Back"
    echo ""
    read -rp "Choose (1-7): " BR_OPT

    case $BR_OPT in
        1)
            msg_bold "Local branches:"
            git branch -v
            ;;
        2)
            msg_info "Fetching remote..."
            git fetch origin 2>/dev/null || true
            msg_bold "Remote branches:"
            git branch -rv
            ;;
        3)
            read -rp "New branch name: " NEW_BR
            if [ -z "$NEW_BR" ]; then
                msg_error "Branch name cannot be empty"
                return
            fi
            read -rp "Base it on (Enter=current, or type branch/tag name): " BASE_BR
            if [ -z "$BASE_BR" ]; then
                git checkout -b "$NEW_BR"
            else
                git checkout -b "$NEW_BR" "$BASE_BR"
            fi
            msg_success "Created and switched to '$NEW_BR'"
            log_action "BRANCH_CREATE" "$NEW_BR"
            ;;
        4)
            msg_bold "Available branches:"
            git branch
            echo ""
            read -rp "Branch name: " SW_BR
            if git rev-parse --verify "$SW_BR" >/dev/null 2>&1; then
                git checkout "$SW_BR"
                msg_success "Switched to '$SW_BR'"
                log_action "BRANCH_SWITCH" "$SW_BR"
            else
                msg_error "Branch '$SW_BR' doesn't exist"
            fi
            ;;
        5)
            read -rp "New name for current branch ($current): " REN_BR
            if [ -z "$REN_BR" ]; then
                msg_error "Name cannot be empty"
                return
            fi
            git branch -m "$REN_BR"
            msg_success "Renamed '$current' -> '$REN_BR'"
            log_action "BRANCH_RENAME" "$current -> $REN_BR"
            ;;
        6)
            msg_bold "Local branches:"
            git branch
            echo ""
            read -rp "Branch to delete: " DEL_BR
            if [ "$DEL_BR" = "$current" ]; then
                msg_error "Cannot delete the branch you're currently on"
                return
            fi
            echo "  1) Safe delete (only if merged)"
            echo "  2) Force delete"
            read -rp "Choose (1/2): " DEL_MODE
            case $DEL_MODE in
                1)
                    if git branch -d "$DEL_BR" 2>/dev/null; then
                        msg_success "Deleted branch '$DEL_BR'"
                    else
                        msg_error "Branch '$DEL_BR' is not fully merged. Use force delete if sure."
                    fi
                    ;;
                2)
                    read -rp "Type 'DELETE' to confirm force-deleting '$DEL_BR': " CONFIRM
                    if [ "$CONFIRM" = "DELETE" ]; then
                        git branch -D "$DEL_BR"
                        msg_success "Force-deleted branch '$DEL_BR'"
                    else
                        echo "Cancelled."
                    fi
                    ;;
                *) echo "Cancelled." ;;
            esac
            log_action "BRANCH_DELETE" "$DEL_BR"
            ;;
        7) return ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# ================================
# Tag management
# ================================
tag_management() {
    msg_header "Tag Management"
    echo ""
    echo "  1) List tags"
    echo "  2) Create lightweight tag"
    echo "  3) Create annotated tag"
    echo "  4) Push tag to remote"
    echo "  5) Push all tags to remote"
    echo "  6) Delete local tag"
    echo "  7) Delete remote tag"
    echo "  8) Back"
    echo ""
    read -rp "Choose (1-8): " TAG_OPT

    case $TAG_OPT in
        1)
            msg_bold "Tags:"
            if git tag -l | head -50 | grep -q .; then
                git tag -l --sort=-version:refname | head -30
                local total
                total=$(git tag -l | wc -l)
                if [ "$total" -gt 30 ]; then
                    msg_dim "  ... and $((total - 30)) more"
                fi
            else
                msg_info "No tags found"
            fi
            ;;
        2)
            read -rp "Tag name (e.g., v1.0.0): " TAG_NAME
            if [ -z "$TAG_NAME" ]; then
                msg_error "Tag name cannot be empty"
                return
            fi
            read -rp "Tag at (Enter=HEAD, or commit hash): " TAG_REF
            TAG_REF=${TAG_REF:-HEAD}
            git tag "$TAG_NAME" "$TAG_REF"
            msg_success "Created tag '$TAG_NAME' at $TAG_REF"
            log_action "TAG_CREATE" "$TAG_NAME"
            ;;
        3)
            read -rp "Tag name (e.g., v1.0.0): " TAG_NAME
            if [ -z "$TAG_NAME" ]; then
                msg_error "Tag name cannot be empty"
                return
            fi
            read -rp "Tag message: " TAG_MSG
            read -rp "Tag at (Enter=HEAD, or commit hash): " TAG_REF
            TAG_REF=${TAG_REF:-HEAD}
            git tag -a "$TAG_NAME" -m "$TAG_MSG" "$TAG_REF"
            msg_success "Created annotated tag '$TAG_NAME' at $TAG_REF"
            log_action "TAG_CREATE" "$TAG_NAME (annotated)"
            ;;
        4)
            read -rp "Tag name to push: " TAG_NAME
            git push origin "$TAG_NAME"
            msg_success "Pushed tag '$TAG_NAME' to remote"
            log_action "TAG_PUSH" "$TAG_NAME"
            ;;
        5)
            read -rp "Push ALL tags to remote? (y/n): " CONFIRM
            if [[ "$CONFIRM" =~ ^[yY]$ ]]; then
                git push origin --tags
                msg_success "All tags pushed to remote"
                log_action "TAG_PUSH" "all tags"
            else
                echo "Cancelled."
            fi
            ;;
        6)
            read -rp "Tag name to delete locally: " TAG_NAME
            if git tag -l "$TAG_NAME" | grep -q .; then
                git tag -d "$TAG_NAME"
                msg_success "Deleted local tag '$TAG_NAME'"
                log_action "TAG_DELETE_LOCAL" "$TAG_NAME"
            else
                msg_error "Tag '$TAG_NAME' not found locally"
            fi
            ;;
        7)
            read -rp "Tag name to delete from remote: " TAG_NAME
            msg_warn "This will delete tag '$TAG_NAME' from the remote!"
            read -rp "Type 'DELETE' to confirm: " CONFIRM
            if [ "$CONFIRM" = "DELETE" ]; then
                git push origin --delete "$TAG_NAME"
                msg_success "Deleted remote tag '$TAG_NAME'"
                log_action "TAG_DELETE_REMOTE" "$TAG_NAME"
            else
                echo "Cancelled."
            fi
            ;;
        8) return ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# ================================
# Stash management
# ================================
stash_management() {
    msg_header "Stash Management"
    echo ""

    local stash_count
    stash_count=$(git stash list 2>/dev/null | wc -l)
    echo "  Current stashes: ${_c_bold}$stash_count${_c_reset}"
    echo ""
    echo "  1) List stashes"
    echo "  2) Stash current changes"
    echo "  3) Apply stash (keep in list)"
    echo "  4) Pop stash (apply and remove)"
    echo "  5) Show stash contents"
    echo "  6) Drop a stash"
    echo "  7) Clear all stashes"
    echo "  8) Back"
    echo ""
    read -rp "Choose (1-8): " STASH_OPT

    case $STASH_OPT in
        1)
            if [ "$stash_count" -eq 0 ]; then
                msg_info "No stashes"
            else
                msg_bold "Stash list:"
                git stash list --format="${_c_bold}%gd${_c_reset}: %s ${_c_dim}(%cr)${_c_reset}"
            fi
            ;;
        2)
            read -rp "Stash message (optional): " STASH_MSG
            local stash_cmd="git stash push"
            if [ -n "$STASH_MSG" ]; then
                stash_cmd="$stash_cmd -m \"$STASH_MSG\""
            fi
            read -rp "Include untracked files? (y/n): " INCL_UNTRACKED
            if [[ "$INCL_UNTRACKED" =~ ^[yY]$ ]]; then
                stash_cmd="$stash_cmd --include-untracked"
            fi
            eval "$stash_cmd"
            msg_success "Changes stashed"
            log_action "STASH_PUSH" "$STASH_MSG"
            ;;
        3)
            if [ "$stash_count" -eq 0 ]; then
                msg_info "No stashes to apply"
                return
            fi
            git stash list
            read -rp "Stash to apply (default: stash@{0}): " STASH_REF
            STASH_REF=${STASH_REF:-stash@\{0\}}
            if git stash apply "$STASH_REF"; then
                msg_success "Stash applied (still in list)"
            else
                msg_error "Failed to apply stash — conflicts may need resolving"
            fi
            ;;
        4)
            if [ "$stash_count" -eq 0 ]; then
                msg_info "No stashes to pop"
                return
            fi
            git stash list
            read -rp "Stash to pop (default: stash@{0}): " STASH_REF
            STASH_REF=${STASH_REF:-stash@\{0\}}
            if git stash pop "$STASH_REF"; then
                msg_success "Stash popped"
            else
                msg_error "Failed to pop stash — conflicts may need resolving"
            fi
            log_action "STASH_POP" "$STASH_REF"
            ;;
        5)
            if [ "$stash_count" -eq 0 ]; then
                msg_info "No stashes"
                return
            fi
            git stash list
            read -rp "Stash to show (default: stash@{0}): " STASH_REF
            STASH_REF=${STASH_REF:-stash@\{0\}}
            git stash show -p "$STASH_REF"
            ;;
        6)
            if [ "$stash_count" -eq 0 ]; then
                msg_info "No stashes to drop"
                return
            fi
            git stash list
            read -rp "Stash to drop: " STASH_REF
            git stash drop "$STASH_REF"
            msg_success "Stash dropped"
            log_action "STASH_DROP" "$STASH_REF"
            ;;
        7)
            if [ "$stash_count" -eq 0 ]; then
                msg_info "No stashes to clear"
                return
            fi
            msg_warn "This will DELETE all $stash_count stash(es)!"
            read -rp "Type 'CLEAR' to confirm: " CONFIRM
            if [ "$CONFIRM" = "CLEAR" ]; then
                git stash clear
                msg_success "All stashes cleared"
                log_action "STASH_CLEAR" "$stash_count stashes"
            else
                echo "Cancelled."
            fi
            ;;
        8) return ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# ================================
# Commit history browser
# ================================
commit_history() {
    msg_header "Commit History"
    echo ""
    echo "  1) Last N commits"
    echo "  2) Search by commit message"
    echo "  3) Filter by author"
    echo "  4) History of a specific file"
    echo "  5) Compact graph view"
    echo "  6) Back"
    echo ""
    read -rp "Choose (1-6): " HIST_OPT

    case $HIST_OPT in
        1)
            read -rp "How many commits? (default: 15): " NUM
            NUM=${NUM:-15}
            git log --oneline --decorate --graph -"$NUM"
            ;;
        2)
            read -rp "Search term: " SEARCH
            if [ -z "$SEARCH" ]; then
                msg_error "Search term cannot be empty"
                return
            fi
            msg_bold "Commits matching '$SEARCH':"
            git log --oneline --grep="$SEARCH" -20 || msg_info "No matches found"
            ;;
        3)
            read -rp "Author name or email: " AUTHOR
            if [ -z "$AUTHOR" ]; then
                msg_error "Author cannot be empty"
                return
            fi
            msg_bold "Commits by '$AUTHOR':"
            git log --oneline --author="$AUTHOR" -20 || msg_info "No matches found"
            ;;
        4)
            read -rp "File path: " FILEPATH
            if [ ! -f "$FILEPATH" ] && ! git log --oneline -1 -- "$FILEPATH" >/dev/null 2>&1; then
                msg_error "File '$FILEPATH' not found in history"
                return
            fi
            msg_bold "History of '$FILEPATH':"
            git log --oneline --follow -20 -- "$FILEPATH"
            ;;
        5)
            git log --oneline --decorate --graph --all -30
            ;;
        6) return ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# ================================
# Amend last commit
# ================================
amend_commit() {
    msg_header "Amend Last Commit"

    if ! git rev-parse HEAD >/dev/null 2>&1; then
        msg_error "No commits to amend"
        return
    fi

    echo ""
    echo "  Last commit:"
    echo "  ${_c_dim}$(git log --oneline -1)${_c_reset}"
    echo ""
    echo "  1) Change commit message only"
    echo "  2) Add more files to last commit (keep message)"
    echo "  3) Add more files and change message"
    echo "  4) Cancel"
    echo ""
    read -rp "Choose (1-4): " AMEND_OPT

    case $AMEND_OPT in
        1)
            read -rp "New commit message: " NEW_MSG
            if [ -z "$NEW_MSG" ]; then
                msg_error "Message cannot be empty"
                return
            fi
            git commit --amend -m "$NEW_MSG"
            msg_success "Commit message amended"
            log_action "AMEND" "message only"
            ;;
        2)
            if ! selective_stage; then
                return
            fi
            git commit --amend --no-edit
            msg_success "Files added to last commit"
            log_action "AMEND" "added files"
            ;;
        3)
            if ! selective_stage; then
                return
            fi
            read -rp "New commit message: " NEW_MSG
            if [ -z "$NEW_MSG" ]; then
                msg_error "Message cannot be empty"
                return
            fi
            git commit --amend -m "$NEW_MSG"
            msg_success "Commit amended with new files and message"
            log_action "AMEND" "files + message"
            ;;
        4) echo "Cancelled." ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# ================================
# .gitignore helper
# ================================
gitignore_helper() {
    msg_header ".gitignore Helper"

    if [ -f .gitignore ]; then
        local lines
        lines=$(wc -l < .gitignore)
        msg_info "Existing .gitignore found ($lines lines)"
    else
        msg_info "No .gitignore file found — will create one"
    fi

    echo ""
    echo "  1) Add Node.js patterns"
    echo "  2) Add Python patterns"
    echo "  3) Add PHP / Laravel patterns"
    echo "  4) Add WordPress patterns"
    echo "  5) Add Go patterns"
    echo "  6) Add common IDE/OS patterns"
    echo "  7) Add custom pattern"
    echo "  8) View current .gitignore"
    echo "  9) Back"
    echo ""
    read -rp "Choose (1-9): " IGN_OPT

    local patterns=""
    case $IGN_OPT in
        1)
            patterns="# Node.js
node_modules/
npm-debug.log*
yarn-debug.log*
yarn-error.log*
.npm
.yarn-integrity
dist/
build/
.env
.env.*"
            ;;
        2)
            patterns="# Python
__pycache__/
*.py[cod]
*\$py.class
*.so
.Python
env/
venv/
.venv/
*.egg-info/
dist/
build/
.env"
            ;;
        3)
            patterns="# PHP / Laravel
/vendor/
/node_modules/
.env
.env.backup
.phpunit.result.cache
Homestead.json
Homestead.yaml
/storage/*.key
/public/hot
/public/storage
/bootstrap/cache/*"
            ;;
        4)
            patterns="# WordPress
wp-content/uploads/
wp-content/upgrade/
wp-content/cache/
wp-config.php
.htaccess
*.log"
            ;;
        5)
            patterns="# Go
/vendor/
*.exe
*.exe~
*.dll
*.so
*.dylib
*.test
*.out
go.work"
            ;;
        6)
            patterns="# IDE & OS
.idea/
.vscode/
*.swp
*.swo
*~
.DS_Store
Thumbs.db
*.sublime-project
*.sublime-workspace"
            ;;
        7)
            read -rp "Enter pattern to add: " CUSTOM_PAT
            if [ -n "$CUSTOM_PAT" ]; then
                echo "$CUSTOM_PAT" >> .gitignore
                msg_success "Added '$CUSTOM_PAT' to .gitignore"
                log_action "GITIGNORE" "custom: $CUSTOM_PAT"
            fi
            return
            ;;
        8)
            if [ -f .gitignore ]; then
                msg_bold "Current .gitignore:"
                msg_line
                cat .gitignore
                msg_line
            else
                msg_info "No .gitignore file"
            fi
            return
            ;;
        9) return ;;
        *) msg_warn "Invalid option"; return ;;
    esac

    if [ -n "$patterns" ]; then
        echo "" >> .gitignore
        echo "$patterns" >> .gitignore
        msg_success "Patterns added to .gitignore"
        log_action "GITIGNORE" "template added"
    fi
}

# ================================
# Detailed comparison with remote
# ================================
show_detailed_diff() {
    msg_header "Detailed Repository Comparison"

    msg_info "Fetching latest from remote..."
    if ! git fetch origin 2>/dev/null; then
        msg_warn "Cannot fetch from remote. Repository might not exist on GitHub."
        return
    fi

    CURRENT_BRANCH=$(git branch --show-current || echo "")
    if [ -z "$CURRENT_BRANCH" ]; then
        msg_warn "No current branch (no commits yet)."
        return
    fi

    if ! git rev-parse --verify "origin/$CURRENT_BRANCH" >/dev/null 2>&1; then
        msg_warn "Remote branch 'origin/$CURRENT_BRANCH' doesn't exist"
        echo "Local commits not on remote:"
        git log --oneline -10 || true
        return
    fi

    AHEAD=$(git rev-list --count "origin/$CURRENT_BRANCH..$CURRENT_BRANCH" 2>/dev/null || echo "0")
    BEHIND=$(git rev-list --count "$CURRENT_BRANCH..origin/$CURRENT_BRANCH" 2>/dev/null || echo "0")

    echo ""
    msg_bold "Commit Status:"
    echo "  ${_c_green}Ahead of remote:  $AHEAD commits${_c_reset}"
    echo "  ${_c_yellow}Behind remote:    $BEHIND commits${_c_reset}"

    if [ "${AHEAD:-0}" -gt 0 ]; then
        echo ""
        msg_bold "Local commits not on remote:"
        git log --oneline "origin/$CURRENT_BRANCH..$CURRENT_BRANCH"
    fi

    if [ "${BEHIND:-0}" -gt 0 ]; then
        echo ""
        msg_bold "Remote commits not in local:"
        git log --oneline "$CURRENT_BRANCH..origin/$CURRENT_BRANCH"
    fi

    echo ""
    msg_bold "File Differences:"
    git diff --name-status "origin/$CURRENT_BRANCH" 2>/dev/null | while read -r status file; do
        case $status in
            A) echo "  ${_c_green}+ Added:${_c_reset} $file" ;;
            D) echo "  ${_c_red}- Deleted:${_c_reset} $file" ;;
            M) echo "  ${_c_yellow}~ Modified:${_c_reset} $file" ;;
            R*) echo "  ${_c_blue}> Renamed:${_c_reset} $file" ;;
            *) [ -n "$status" ] && echo "  ? $status: $file" ;;
        esac
    done

    if ! git diff --quiet || ! git diff --cached --quiet; then
        echo ""
        msg_warn "Uncommitted changes:"
        git status -s
    fi
    msg_line
}

# ================================
# Merge operations
# ================================
perform_merge() {
    msg_header "Merge Options"

    CURRENT_BRANCH=$(git branch --show-current || echo "main")

    echo ""
    echo "  1) Merge remote $CURRENT_BRANCH into local"
    echo "  2) Merge another local branch into current"
    echo "  3) Merge remote branch (different name) into current"
    echo "  4) Create merge request message"
    read -rp "Choose option (1/2/3/4): " MERGE_OPT

    case $MERGE_OPT in
        1)
            msg_info "Fetching latest from remote..."
            git fetch origin
            if ! git rev-parse --verify "origin/$CURRENT_BRANCH" >/dev/null 2>&1; then
                msg_error "Remote branch 'origin/$CURRENT_BRANCH' doesn't exist"
                return
            fi
            if ! git diff --quiet || ! git diff --cached --quiet; then
                msg_warn "You have uncommitted changes. Please commit or stash them first."
                read -rp "Stash changes now? (y/n): " STASH
                if [[ "$STASH" =~ ^[yY]$ ]]; then
                    git stash push -m "Auto-stash before merge"
                    msg_success "Changes stashed"
                else
                    return
                fi
            fi
            echo "Merging origin/$CURRENT_BRANCH into $CURRENT_BRANCH..."
            if git merge "origin/$CURRENT_BRANCH"; then
                msg_success "Merge successful!"
                if git stash list | grep -q "Auto-stash before merge"; then
                    read -rp "Apply stashed changes? (y/n): " APPLY_STASH
                    if [[ "$APPLY_STASH" =~ ^[yY]$ ]]; then
                        git stash pop || msg_warn "Conflicts when applying stash. Resolve manually."
                    fi
                fi
                log_action "MERGE" "origin/$CURRENT_BRANCH -> $CURRENT_BRANCH"
            else
                msg_error "Merge conflicts detected! Resolve them and run 'git merge --continue'"
            fi
            ;;
        2)
            echo "Available local branches:"
            git branch
            read -rp "Enter branch name to merge into $CURRENT_BRANCH: " MERGE_BRANCH
            if ! git rev-parse --verify "$MERGE_BRANCH" >/dev/null 2>&1; then
                msg_error "Branch '$MERGE_BRANCH' doesn't exist"
                return
            fi
            if git merge "$MERGE_BRANCH"; then
                msg_success "Successfully merged $MERGE_BRANCH into $CURRENT_BRANCH"
                log_action "MERGE" "$MERGE_BRANCH -> $CURRENT_BRANCH"
            else
                msg_error "Merge conflicts detected! Resolve them and run 'git merge --continue'"
            fi
            ;;
        3)
            git fetch origin
            echo "Available remote branches:"
            git branch -r
            read -rp "Enter remote branch name (e.g., origin/feature-branch): " REMOTE_BRANCH
            if ! git rev-parse --verify "$REMOTE_BRANCH" >/dev/null 2>&1; then
                msg_error "Remote branch '$REMOTE_BRANCH' doesn't exist"
                return
            fi
            if git merge "$REMOTE_BRANCH"; then
                msg_success "Successfully merged $REMOTE_BRANCH into $CURRENT_BRANCH"
                log_action "MERGE" "$REMOTE_BRANCH -> $CURRENT_BRANCH"
            else
                msg_error "Merge conflicts detected! Resolve them and run 'git merge --continue'"
            fi
            ;;
        4)
            echo "Creating merge commit message..."
            read -rp "Enter source branch: " SOURCE
            read -rp "Enter target branch: " TARGET
            read -rp "Enter brief description: " DESC
            echo ""
            msg_bold "Suggested commit message:"
            msg_line
            echo "Merge $SOURCE into $TARGET"
            echo ""
            echo "$DESC"
            msg_line
            ;;
        *) echo "Bye." ;;
    esac
}

# ================================
# Pull and merge
# ================================
pull_and_merge() {
    msg_header "Pull and Merge"

    CURRENT_BRANCH=$(git branch --show-current || echo "main")

    if ! git diff --quiet || ! git diff --cached --quiet; then
        msg_warn "You have uncommitted changes."
        echo "  1) Stash changes and pull"
        echo "  2) Commit changes and pull"
        echo "  3) Cancel"
        read -rp "Choose option (1/2/3): " PULL_OPT
        case $PULL_OPT in
            1)
                git stash push -m "Auto-stash before pull"
                msg_success "Changes stashed"
                ;;
            2)
                read -rp "Enter commit message: " COMMIT_MSG
                git add .
                git commit -m "$COMMIT_MSG"
                msg_success "Changes committed"
                ;;
            3|*) echo "Cancelled."; return ;;
        esac
    fi

    msg_info "Pulling from origin/$CURRENT_BRANCH..."
    if git pull origin "$CURRENT_BRANCH"; then
        msg_success "Pull successful!"
        if git stash list | grep -q "Auto-stash before pull"; then
            read -rp "Apply stashed changes? (y/n): " APPLY_STASH
            if [[ "$APPLY_STASH" =~ ^[yY]$ ]]; then
                git stash pop || msg_warn "Conflicts when applying stash. Resolve manually."
            fi
        fi
        log_action "PULL" "origin/$CURRENT_BRANCH"
    else
        msg_error "Pull failed. You may have conflicts to resolve."
        echo "After resolving conflicts, run:"
        echo "  git add ."
        echo "  git commit"
    fi
}

# ================================
# Sync local with remote
# ================================
sync_with_remote() {
    msg_header "Sync Local with Remote (Override Local)"

    CURRENT_BRANCH=$(git branch --show-current || echo "main")

    msg_info "Fetching latest from remote..."
    if ! git fetch origin 2>/dev/null; then
        msg_error "Cannot fetch from remote. Check your connection or remote repository."
        return
    fi

    if ! git rev-parse --verify "origin/$CURRENT_BRANCH" >/dev/null 2>&1; then
        msg_error "Remote branch 'origin/$CURRENT_BRANCH' doesn't exist"
        echo "Available remote branches:"
        git branch -r
        read -rp "Enter remote branch name to sync (e.g., main): " REMOTE_BRANCH
        if ! git rev-parse --verify "origin/$REMOTE_BRANCH" >/dev/null 2>&1; then
            msg_error "Branch 'origin/$REMOTE_BRANCH' doesn't exist either. Aborting."
            return
        fi
        CURRENT_BRANCH="$REMOTE_BRANCH"
    fi

    echo ""
    msg_warn "WARNING: This will DISCARD all local changes!"
    echo ""

    if ! git diff --quiet || ! git diff --cached --quiet; then
        msg_bold "Uncommitted changes that will be LOST:"
        git status -s
        echo ""
    fi

    AHEAD=$(git rev-list --count "origin/$CURRENT_BRANCH..$CURRENT_BRANCH" 2>/dev/null || echo "0")
    if [ "${AHEAD:-0}" -gt 0 ]; then
        msg_bold "Local commits that will be LOST:"
        git log --oneline "origin/$CURRENT_BRANCH..$CURRENT_BRANCH"
        echo ""
    fi

    BEHIND=$(git rev-list --count "$CURRENT_BRANCH..origin/$CURRENT_BRANCH" 2>/dev/null || echo "0")
    if [ "${BEHIND:-0}" -gt 0 ]; then
        msg_bold "Remote commits you will receive:"
        git log --oneline "$CURRENT_BRANCH..origin/$CURRENT_BRANCH"
        echo ""
    fi

    read -rp "Type 'SYNC' to override local with remote: " CONFIRM
    if [ "$CONFIRM" != "SYNC" ]; then
        echo "Sync cancelled."
        return
    fi

    echo "Resetting to origin/$CURRENT_BRANCH..."
    git reset --hard "origin/$CURRENT_BRANCH"

    read -rp "Also delete untracked files? (y/n): " CLEAN
    if [[ "$CLEAN" =~ ^[yY]$ ]]; then
        git clean -fd
        msg_success "Untracked files removed"
    fi

    echo ""
    msg_success "Local repository synced with origin/$CURRENT_BRANCH"
    git status -s || echo "Working directory clean"
    log_action "SYNC" "reset to origin/$CURRENT_BRANCH"
}

# ================================
# Reset repository (DANGEROUS)
# ================================
reset_repository() {
    msg_header "DANGEROUS: Repository Reset Options"
    echo ""
    echo "  ${_c_red}WARNING: These operations can cause DATA LOSS!${_c_reset}"
    echo ""
    echo "  1) Soft reset (keep changes as uncommitted)"
    echo "  2) Mixed reset (keep changes in working directory)"
    echo "  3) Hard reset to specific commit"
    echo "  4) Hard reset to remote branch (lose all local changes)"
    echo "  5) Complete reset (delete and re-clone)"
    echo "  6) Cancel"
    read -rp "Choose option (1-6): " RESET_OPT

    case $RESET_OPT in
        1)
            read -rp "Reset to how many commits back? (default: 1): " COMMITS
            COMMITS=${COMMITS:-1}
            msg_warn "This will undo the last $COMMITS commit(s) but keep changes"
            read -rp "Type 'SOFT RESET' to confirm: " CONFIRM
            if [ "$CONFIRM" = "SOFT RESET" ]; then
                git reset --soft "HEAD~$COMMITS"
                msg_success "Soft reset completed"
                git status
                log_action "RESET_SOFT" "$COMMITS commits"
            else
                echo "Reset cancelled"
            fi
            ;;
        2)
            read -rp "Reset to how many commits back? (default: 1): " COMMITS
            COMMITS=${COMMITS:-1}
            msg_warn "This will undo the last $COMMITS commit(s), unstage files, but keep changes"
            read -rp "Type 'MIXED RESET' to confirm: " CONFIRM
            if [ "$CONFIRM" = "MIXED RESET" ]; then
                git reset --mixed "HEAD~$COMMITS"
                msg_success "Mixed reset completed"
                git status
                log_action "RESET_MIXED" "$COMMITS commits"
            else
                echo "Reset cancelled"
            fi
            ;;
        3)
            echo "Recent commits:"
            git log --oneline -10 || true
            read -rp "Enter commit hash to reset to: " COMMIT_HASH
            msg_warn "This will DELETE all changes after commit $COMMIT_HASH"
            read -rp "Type 'HARD RESET' to confirm: " CONFIRM
            if [ "$CONFIRM" = "HARD RESET" ]; then
                read -rp "Type 'DELETE MY WORK' as second confirmation: " CONFIRM2
                if [ "$CONFIRM2" = "DELETE MY WORK" ]; then
                    git reset --hard "$COMMIT_HASH"
                    msg_success "Hard reset to $COMMIT_HASH completed"
                    log_action "RESET_HARD" "to $COMMIT_HASH"
                else
                    echo "Reset cancelled"
                fi
            else
                echo "Reset cancelled"
            fi
            ;;
        4)
            CURRENT_BRANCH=$(git branch --show-current || echo "main")
            msg_warn "This will DELETE ALL local changes and match origin/$CURRENT_BRANCH exactly"
            read -rp "Type 'DESTROY LOCAL' to confirm: " CONFIRM
            if [ "$CONFIRM" = "DESTROY LOCAL" ]; then
                read -rp "Type 'I UNDERSTAND' as second confirmation: " CONFIRM2
                if [ "$CONFIRM2" = "I UNDERSTAND" ]; then
                    git fetch origin
                    git reset --hard "origin/$CURRENT_BRANCH"
                    msg_success "Reset to origin/$CURRENT_BRANCH completed"
                    log_action "RESET_HARD" "to origin/$CURRENT_BRANCH"
                else
                    echo "Reset cancelled"
                fi
            else
                echo "Reset cancelled"
            fi
            ;;
        5)
            echo ""
            echo "  ${_c_red}${_c_bold}EXTREME DANGER: This will DELETE the entire repository and re-clone it${_c_reset}"
            echo "  ${_c_red}ALL uncommitted changes, stashes, and local branches will be LOST FOREVER!${_c_reset}"
            read -rp "Type 'NUCLEAR OPTION' to confirm: " CONFIRM
            if [ "$CONFIRM" = "NUCLEAR OPTION" ]; then
                read -rp "Type 'DELETE EVERYTHING' as final confirmation: " CONFIRM2
                if [ "$CONFIRM2" = "DELETE EVERYTHING" ]; then
                    REMOTE_URL=$(git remote get-url origin)
                    log_action "RESET_NUCLEAR" "re-clone from $REMOTE_URL"
                    cd ..
                    rm -rf "$DIR_NAME"
                    git clone "$REMOTE_URL" "$DIR_NAME"
                    cd "$DIR_NAME"
                    msg_success "Repository completely reset via re-clone"
                else
                    echo "Reset cancelled"
                fi
            else
                echo "Reset cancelled"
            fi
            ;;
        6) echo "Reset cancelled" ;;
        *) echo "Cancelled." ;;
    esac
}

# ================================
# Clone a remote repository
# ================================
clone_repo() {
    msg_header "Clone Remote Repository"

    if [ -f "$CACHE_FILE" ]; then
        # shellcheck disable=SC1090
        source "$CACHE_FILE"
        msg_dim "Using cached: USERNAME=${USERNAME:-}, EMAIL=${EMAIL:-}, REPO_NAME=${REPO_NAME:-}"
    fi
    if [ -z "${USERNAME:-}" ]; then read -rp "Enter GitHub username: " USERNAME; fi
    if [ -z "${EMAIL:-}" ]; then read -rp "Enter email: " EMAIL; fi
    if [ -z "${REPO_NAME:-}" ]; then
        read -rp "Enter repository name (default: $DIR_NAME): " REPO_NAME
        REPO_NAME=${REPO_NAME:-$DIR_NAME}
    fi
    save_credentials "$USERNAME" "$EMAIL" "$REPO_NAME"

    if ! ensure_ssh_setup "$USERNAME" "$EMAIL"; then
        msg_error "SSH setup required. Please set up SSH first."
        return
    fi

    REMOTE_URL="git@github-$USERNAME:$USERNAME/$REPO_NAME.git"

    read -rp "Directory to clone into (default: $REPO_NAME): " TARGET_DIR
    TARGET_DIR=${TARGET_DIR:-$REPO_NAME}

    if [ -d "$TARGET_DIR" ]; then
        if [ -d "$TARGET_DIR/.git" ]; then
            msg_warn "'$TARGET_DIR' is already a Git repository, cancelling clone."
            return
        fi
        if [ "$(ls -A "$TARGET_DIR")" ]; then
            msg_warn "'$TARGET_DIR' exists and is not empty. Choose action:"
            echo "   1) Create subdirectory '$TARGET_DIR/$REPO_NAME' and clone there"
            echo "   2) Init in that directory + bind remote, then try pull"
            echo "   3) Cancel"
            read -rp "Choose (1/2/3): " EXIST_OPT
            case $EXIST_OPT in
                1)
                    TARGET_DIR="$TARGET_DIR/$REPO_NAME"
                    mkdir -p "$TARGET_DIR"
                    ;;
                2)
                    (
                      cd "$TARGET_DIR" && \
                      git init -b main && \
                      git remote remove origin 2>/dev/null || true && \
                      git remote add origin "$REMOTE_URL" && \
                      git config --local user.name "$USERNAME" && \
                      git config --local user.email "$EMAIL" && \
                      git config --global --add safe.directory "$(pwd)" && \
                      echo "Fetching..." && git fetch origin && \
                      DEFAULT_BRANCH=$(git remote show origin 2>/dev/null | sed -n 's/.*HEAD branch: //p') && \
                      DEFAULT_BRANCH=${DEFAULT_BRANCH:-main} && \
                      if git ls-remote --exit-code --heads origin "$DEFAULT_BRANCH" >/dev/null 2>&1; then
                          git checkout -B "$DEFAULT_BRANCH" && git pull origin "$DEFAULT_BRANCH"
                      else
                          echo "Remote branch '$DEFAULT_BRANCH' doesn't exist, keeping local main"
                      fi && \
                      echo "Initialized & linked to $REMOTE_URL"
                    ) || { msg_error "Init+pull failed"; return; }
                    log_action "CLONE" "init+link $REMOTE_URL in $TARGET_DIR"
                    return
                    ;;
                *) echo "Cancelled."; return ;;
            esac
        fi
    fi

    msg_info "Cloning from: $REMOTE_URL"
    echo "Into directory: $TARGET_DIR"
    if ! git clone "$REMOTE_URL" "$TARGET_DIR"; then
        msg_error "Clone failed."
        echo ""
        echo "Possible causes:"
        echo "  1) Repository doesn't exist on GitHub"
        echo "  2) SSH key not added to GitHub account"
        echo "  3) SSH config missing Host 'github-$USERNAME'"
        echo ""
        read -rp "Set up/verify SSH key now? (y/n): " FIX_SSH
        if [[ "$FIX_SSH" =~ ^[yY]$ ]]; then
            setup_ssh_key "$USERNAME" "$EMAIL"
        fi
        return
    fi

    cd "$TARGET_DIR" || { msg_error "Cannot enter directory $TARGET_DIR"; return; }

    git config --local user.name "$USERNAME"
    git config --local user.email "$EMAIL"
    git config --global --add safe.directory "$(pwd)" 2>/dev/null || true

    msg_success "Clone completed"
    echo "Remote URL:"
    git remote -v
    echo "Current branch: $(git branch --show-current || echo "unknown")"
    msg_line
    git status -s || true
    log_action "CLONE" "$REMOTE_URL -> $TARGET_DIR"
}

# ================================
# Cherry-pick support
# ================================
cherry_pick_menu() {
    msg_header "Cherry-Pick"

    if ! git rev-parse HEAD >/dev/null 2>&1; then
        msg_error "No commits in this repository yet"
        return
    fi

    echo ""
    echo "  1) Pick a single commit by hash"
    echo "  2) Pick from another branch (browse commits)"
    echo "  3) Pick a range of commits"
    echo "  4) Abort current cherry-pick (if in progress)"
    echo "  5) Continue cherry-pick (after resolving conflicts)"
    echo "  6) Back"
    echo ""
    read -rp "Choose (1-6): " CP_OPT

    case $CP_OPT in
        1)
            echo ""
            msg_bold "Recent commits (all branches):"
            git log --oneline --all -20
            echo ""
            read -rp "Commit hash to cherry-pick: " CP_HASH
            if [ -z "$CP_HASH" ]; then
                msg_error "No commit hash provided"
                return
            fi
            if ! git rev-parse --verify "$CP_HASH" >/dev/null 2>&1; then
                msg_error "Invalid commit hash: $CP_HASH"
                return
            fi
            msg_info "Cherry-picking $CP_HASH..."
            msg_dim "$(git log --oneline -1 "$CP_HASH")"
            if run_git cherry-pick "$CP_HASH"; then
                msg_success "Cherry-pick successful!"
                log_action "CHERRY_PICK" "$CP_HASH"
            else
                msg_error "Cherry-pick conflict! Resolve conflicts, then:"
                echo "  git-connect cherry-pick  (option 5 to continue)"
                echo "  git-connect cherry-pick  (option 4 to abort)"
            fi
            ;;
        2)
            msg_bold "Local branches:"
            git branch
            echo ""
            read -rp "Branch to pick from: " SRC_BRANCH
            if ! git rev-parse --verify "$SRC_BRANCH" >/dev/null 2>&1; then
                msg_error "Branch '$SRC_BRANCH' not found"
                return
            fi
            local current
            current=$(git branch --show-current)
            echo ""
            msg_bold "Commits in '$SRC_BRANCH' not in '$current':"
            local commit_list
            commit_list=$(git log --oneline "$current..$SRC_BRANCH" 2>/dev/null)
            if [ -z "$commit_list" ]; then
                msg_info "No unique commits in '$SRC_BRANCH'"
                return
            fi
            echo "$commit_list"
            echo ""
            read -rp "Commit hash to cherry-pick: " CP_HASH
            if [ -z "$CP_HASH" ]; then
                msg_error "No commit hash provided"
                return
            fi
            if run_git cherry-pick "$CP_HASH"; then
                msg_success "Cherry-pick successful!"
                log_action "CHERRY_PICK" "$CP_HASH from $SRC_BRANCH"
            else
                msg_error "Cherry-pick conflict! Resolve, then continue or abort."
            fi
            ;;
        3)
            echo ""
            msg_bold "Recent commits (all branches):"
            git log --oneline --all -25
            echo ""
            echo "Enter a range: oldest_commit..newest_commit"
            echo "  (oldest is EXCLUDED, newest is INCLUDED)"
            read -rp "Range: " CP_RANGE
            if [ -z "$CP_RANGE" ]; then
                msg_error "No range provided"
                return
            fi
            msg_info "Cherry-picking range $CP_RANGE..."
            if run_git cherry-pick "$CP_RANGE"; then
                msg_success "Cherry-pick range successful!"
                log_action "CHERRY_PICK_RANGE" "$CP_RANGE"
            else
                msg_error "Cherry-pick conflict! Resolve, then continue or abort."
            fi
            ;;
        4)
            if git cherry-pick --abort 2>/dev/null; then
                msg_success "Cherry-pick aborted"
                log_action "CHERRY_PICK_ABORT"
            else
                msg_info "No cherry-pick in progress"
            fi
            ;;
        5)
            if git cherry-pick --continue 2>/dev/null; then
                msg_success "Cherry-pick continued successfully"
                log_action "CHERRY_PICK_CONTINUE"
            else
                msg_error "Cannot continue — resolve remaining conflicts first"
            fi
            ;;
        6) return ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# ================================
# Multi-remote management
# ================================
remote_management() {
    msg_header "Remote Management"
    echo ""

    msg_bold "Current remotes:"
    if git remote -v 2>/dev/null | grep -q .; then
        git remote -v | while read -r name url direction; do
            echo "  ${_c_cyan}$name${_c_reset}  $url  ${_c_dim}$direction${_c_reset}"
        done
    else
        msg_info "No remotes configured"
    fi

    echo ""
    echo "  1) Add new remote"
    echo "  2) Remove a remote"
    echo "  3) Rename a remote"
    echo "  4) Change remote URL"
    echo "  5) Fetch from a specific remote"
    echo "  6) Push to a specific remote"
    echo "  7) Show remote details"
    echo "  8) Back"
    echo ""
    read -rp "Choose (1-8): " RM_OPT

    case $RM_OPT in
        1)
            read -rp "Remote name (e.g., upstream, backup): " RM_NAME
            if [ -z "$RM_NAME" ]; then
                msg_error "Remote name cannot be empty"
                return
            fi
            if git remote get-url "$RM_NAME" >/dev/null 2>&1; then
                msg_error "Remote '$RM_NAME' already exists"
                return
            fi
            echo ""
            echo "  URL format options:"
            echo "  1) SSH with git-connect format (git@github-USER:USER/REPO.git)"
            echo "  2) Regular SSH (git@github.com:USER/REPO.git)"
            echo "  3) HTTPS (https://github.com/USER/REPO.git)"
            echo "  4) Custom URL"
            read -rp "Choose (1/2/3/4): " URL_FMT
            local remote_url=""
            case $URL_FMT in
                1)
                    read -rp "GitHub username: " R_USER
                    read -rp "Repository name: " R_REPO
                    remote_url="git@github-$R_USER:$R_USER/$R_REPO.git"
                    ;;
                2)
                    read -rp "GitHub username: " R_USER
                    read -rp "Repository name: " R_REPO
                    remote_url="git@github.com:$R_USER/$R_REPO.git"
                    ;;
                3)
                    read -rp "GitHub username: " R_USER
                    read -rp "Repository name: " R_REPO
                    remote_url="https://github.com/$R_USER/$R_REPO.git"
                    ;;
                4)
                    read -rp "Full URL: " remote_url
                    ;;
                *) echo "Cancelled."; return ;;
            esac
            if [ -n "$remote_url" ]; then
                run_git remote add "$RM_NAME" "$remote_url"
                msg_success "Added remote '$RM_NAME' -> $remote_url"
                log_action "REMOTE_ADD" "$RM_NAME = $remote_url"
            fi
            ;;
        2)
            read -rp "Remote name to remove: " RM_NAME
            if ! git remote get-url "$RM_NAME" >/dev/null 2>&1; then
                msg_error "Remote '$RM_NAME' doesn't exist"
                return
            fi
            msg_warn "Remove remote '$RM_NAME'?"
            read -rp "Type 'REMOVE' to confirm: " CONFIRM
            if [ "$CONFIRM" = "REMOVE" ]; then
                run_git remote remove "$RM_NAME"
                msg_success "Remote '$RM_NAME' removed"
                log_action "REMOTE_REMOVE" "$RM_NAME"
            else
                echo "Cancelled."
            fi
            ;;
        3)
            read -rp "Current remote name: " OLD_NAME
            if ! git remote get-url "$OLD_NAME" >/dev/null 2>&1; then
                msg_error "Remote '$OLD_NAME' doesn't exist"
                return
            fi
            read -rp "New name: " NEW_NAME
            run_git remote rename "$OLD_NAME" "$NEW_NAME"
            msg_success "Renamed '$OLD_NAME' -> '$NEW_NAME'"
            log_action "REMOTE_RENAME" "$OLD_NAME -> $NEW_NAME"
            ;;
        4)
            read -rp "Remote name: " RM_NAME
            if ! git remote get-url "$RM_NAME" >/dev/null 2>&1; then
                msg_error "Remote '$RM_NAME' doesn't exist"
                return
            fi
            echo "  Current URL: $(git remote get-url "$RM_NAME")"
            read -rp "New URL: " NEW_URL
            if [ -n "$NEW_URL" ]; then
                run_git remote set-url "$RM_NAME" "$NEW_URL"
                msg_success "Updated URL for '$RM_NAME'"
                log_action "REMOTE_SET_URL" "$RM_NAME = $NEW_URL"
            fi
            ;;
        5)
            read -rp "Remote name to fetch from (default: origin): " RM_NAME
            RM_NAME=${RM_NAME:-origin}
            msg_info "Fetching from $RM_NAME..."
            if run_git fetch "$RM_NAME"; then
                msg_success "Fetch from '$RM_NAME' complete"
                log_action "REMOTE_FETCH" "$RM_NAME"
            else
                msg_error "Fetch failed"
            fi
            ;;
        6)
            read -rp "Remote name to push to: " RM_NAME
            if ! git remote get-url "$RM_NAME" >/dev/null 2>&1; then
                msg_error "Remote '$RM_NAME' doesn't exist"
                return
            fi
            local branch
            branch=$(git branch --show-current || echo "main")
            read -rp "Branch to push (default: $branch): " PUSH_BR
            PUSH_BR=${PUSH_BR:-$branch}
            msg_info "Pushing $PUSH_BR to $RM_NAME..."
            if run_git push -u "$RM_NAME" "$PUSH_BR"; then
                msg_success "Pushed $PUSH_BR to $RM_NAME"
                log_action "REMOTE_PUSH" "$PUSH_BR -> $RM_NAME"
            else
                msg_error "Push failed"
            fi
            ;;
        7)
            read -rp "Remote name (default: origin): " RM_NAME
            RM_NAME=${RM_NAME:-origin}
            git remote show "$RM_NAME" 2>/dev/null || msg_error "Cannot reach remote '$RM_NAME'"
            ;;
        8) return ;;
        *) msg_warn "Invalid option" ;;
    esac
}

# ================================
# Auto-generated commit messages
# ================================
generate_commit_message() {
    local added=0 modified=0 deleted=0 renamed=0
    local added_files=() modified_files=() deleted_files=()

    while IFS= read -r line; do
        local status="${line:0:2}"
        local file="${line:3}"
        case "$status" in
            A?|?A)
                added=$((added + 1))
                added_files+=("$(basename "$file")")
                ;;
            M?|?M|MM)
                modified=$((modified + 1))
                modified_files+=("$(basename "$file")")
                ;;
            D?|?D)
                deleted=$((deleted + 1))
                deleted_files+=("$(basename "$file")")
                ;;
            R?)
                renamed=$((renamed + 1))
                ;;
        esac
    done < <(git status --porcelain 2>/dev/null)

    local total=$((added + modified + deleted + renamed))
    if [ "$total" -eq 0 ]; then
        echo "No changes"
        return
    fi

    # Build summary message
    local parts=()
    if [ "$added" -gt 0 ]; then
        if [ "$added" -eq 1 ]; then
            parts+=("Add ${added_files[0]}")
        else
            parts+=("Add $added files")
        fi
    fi
    if [ "$modified" -gt 0 ]; then
        if [ "$modified" -eq 1 ]; then
            parts+=("Update ${modified_files[0]}")
        else
            parts+=("Update $modified files")
        fi
    fi
    if [ "$deleted" -gt 0 ]; then
        if [ "$deleted" -eq 1 ]; then
            parts+=("Remove ${deleted_files[0]}")
        else
            parts+=("Remove $deleted files")
        fi
    fi
    if [ "$renamed" -gt 0 ]; then
        parts+=("Rename $renamed files")
    fi

    # Join parts
    local msg=""
    for i in "${!parts[@]}"; do
        if [ "$i" -eq 0 ]; then
            msg="${parts[$i]}"
        elif [ "$i" -eq $(( ${#parts[@]} - 1 )) ]; then
            msg="$msg; ${parts[$i]}"
        else
            msg="$msg; ${parts[$i]}"
        fi
    done

    echo "$msg"
}

# Prompt for commit message with auto-suggestion
prompt_commit_message() {
    local suggested
    suggested=$(generate_commit_message)

    echo ""
    msg_bold "Suggested commit message:"
    echo "  ${_c_dim}$suggested${_c_reset}"
    echo ""
    read -rp "Commit message (Enter to accept suggestion): " USER_MSG

    if [ -z "$USER_MSG" ]; then
        COMMIT_MSG="$suggested"
    else
        COMMIT_MSG="$USER_MSG"
    fi
}


# ================================
# Conventional commits
# ================================
conventional_commit() {
    msg_header "Conventional Commit Builder"

    local types=(
        "feat"
        "fix"
        "chore"
        "docs"
        "refactor"
        "style"
        "test"
        "perf"
        "ci"
        "build"
    )

    msg_bold "Select commit type:"
    msg_line
    local i
    for i in "${!types[@]}"; do
        printf "  %s) %s\n" "$((i + 1))" "${types[$i]}"
    done
    msg_line

    local type_choice
    read -rp "Enter choice [1-10]: " type_choice

    if [[ -z "$type_choice" ]] || [[ "$type_choice" -lt 1 ]] || [[ "$type_choice" -gt 10 ]]; then
        msg_error "Invalid selection."
        return 1
    fi

    local commit_type="${types[$((type_choice - 1))]}"
    msg_info "Selected type: ${_c_bold}${commit_type}${_c_reset}"

    local scope
    read -rp "Enter scope (optional, e.g. auth, api): " scope

    local breaking=""
    local breaking_choice
    read -rp "Is this a breaking change? [y/N]: " breaking_choice
    if [[ "$breaking_choice" =~ ^[Yy]$ ]]; then
        breaking="!"
    fi

    local description
    read -rp "Enter commit description: " description

    if [[ -z "$description" ]]; then
        msg_error "Commit description cannot be empty."
        return 1
    fi

    local prefix="${commit_type}"
    if [[ -n "$scope" ]]; then
        prefix="${prefix}(${scope})"
    fi
    prefix="${prefix}${breaking}"

    COMMIT_MSG="${prefix}: ${description}"

    msg_line
    msg_success "Commit message: ${COMMIT_MSG}"
    log_action "CONVENTIONAL_COMMIT" "$COMMIT_MSG"
}

# ================================
# Interactive rebase helper
# ================================
interactive_rebase_helper() {
    msg_header "Interactive Rebase Helper"

    msg_bold "Recent commits:"
    msg_line
    git log --oneline -10
    msg_line

    msg_bold "Options:"
    echo "  1) Squash last N commits"
    echo "  2) Edit commit messages (last N)"
    echo "  3) Reorder commits"
    echo "  4) Back"
    msg_line

    local choice
    read -rp "Enter choice [1-4]: " choice

    case "$choice" in
        1)
            local num_commits
            read -rp "How many commits to squash? " num_commits

            if [[ -z "$num_commits" ]] || [[ "$num_commits" -lt 2 ]]; then
                msg_error "Must squash at least 2 commits."
                return 1
            fi

            msg_warn "This will rewrite history. Do not use on shared/public branches."
            local confirm
            read -rp "Continue? [y/N]: " confirm
            if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
                msg_info "Aborted."
                return 0
            fi

            msg_info "Squashing last ${num_commits} commits..."
            GIT_SEQUENCE_EDITOR="sed -i '2,\$s/^pick/squash/'" run_git rebase -i "HEAD~${num_commits}"
            log_action "REBASE_SQUASH" "Squashed last ${num_commits} commits"
            ;;
        2)
            local num_commits
            read -rp "How many commits to edit messages for? " num_commits

            if [[ -z "$num_commits" ]] || [[ "$num_commits" -lt 1 ]]; then
                msg_error "Must specify at least 1 commit."
                return 1
            fi

            msg_warn "This will rewrite history. Do not use on shared/public branches."
            local confirm
            read -rp "Continue? [y/N]: " confirm
            if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
                msg_info "Aborted."
                return 0
            fi

            msg_info "Editing messages for last ${num_commits} commits..."
            GIT_SEQUENCE_EDITOR="sed -i 's/^pick/reword/'" run_git rebase -i "HEAD~${num_commits}"
            log_action "REBASE_REWORD" "Editing messages for last ${num_commits} commits"
            ;;
        3)
            local num_commits
            read -rp "How many commits to reorder? " num_commits

            if [[ -z "$num_commits" ]] || [[ "$num_commits" -lt 2 ]]; then
                msg_error "Must reorder at least 2 commits."
                return 1
            fi

            msg_warn "This will rewrite history. Do not use on shared/public branches."
            msg_info "Your editor will open. Reorder the lines to change commit order."
            msg_info "Save and close the editor when done."

            local confirm
            read -rp "Continue? [y/N]: " confirm
            if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
                msg_info "Aborted."
                return 0
            fi

            local editor="${EDITOR:-vi}"
            GIT_SEQUENCE_EDITOR="$editor" run_git rebase -i "HEAD~${num_commits}"
            log_action "REBASE_REORDER" "Reordering last ${num_commits} commits"
            ;;
        4) return 0 ;;
        *) msg_error "Invalid selection." ;;
    esac
}

# ================================
# Worktree management
# ================================
worktree_management() {
    msg_header "Git Worktree Management"

    echo "  1) List worktrees"
    echo "  2) Add worktree"
    echo "  3) Remove worktree"
    echo "  4) Back"
    msg_line

    local choice
    read -rp "Enter choice [1-4]: " choice

    case "$choice" in
        1)
            msg_info "Current worktrees:"
            msg_line
            git worktree list
            msg_line
            log_action "WORKTREE_LIST" "Listed worktrees"
            ;;
        2)
            local branch_name worktree_path create_new

            read -rp "Create a new branch? [y/N]: " create_new
            read -rp "Enter branch name: " branch_name

            if [[ -z "$branch_name" ]]; then
                msg_error "Branch name cannot be empty."
                return 1
            fi

            read -rp "Enter worktree path: " worktree_path

            if [[ -z "$worktree_path" ]]; then
                msg_error "Worktree path cannot be empty."
                return 1
            fi

            if [[ "$create_new" =~ ^[Yy]$ ]]; then
                msg_info "Creating new worktree with new branch '${branch_name}' at '${worktree_path}'..."
                run_git worktree add -b "$branch_name" "$worktree_path"
                log_action "WORKTREE_ADD" "Added worktree at ${worktree_path} with new branch ${branch_name}"
            else
                msg_info "Adding worktree for branch '${branch_name}' at '${worktree_path}'..."
                run_git worktree add "$worktree_path" "$branch_name"
                log_action "WORKTREE_ADD" "Added worktree at ${worktree_path} for branch ${branch_name}"
            fi

            msg_success "Worktree created successfully."
            ;;
        3)
            msg_info "Current worktrees:"
            msg_line
            git worktree list
            msg_line

            local remove_path
            read -rp "Enter worktree path to remove: " remove_path

            if [[ -z "$remove_path" ]]; then
                msg_error "Worktree path cannot be empty."
                return 1
            fi

            local confirm
            read -rp "Remove worktree at '${remove_path}'? [y/N]: " confirm
            if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
                msg_info "Aborted."
                return 0
            fi

            run_git worktree remove "$remove_path"
            msg_success "Worktree removed."
            log_action "WORKTREE_REMOVE" "Removed worktree at ${remove_path}"
            ;;
        4) return 0 ;;
        *) msg_error "Invalid selection." ;;
    esac
}

# ================================
# Submodule management
# ================================
submodule_management() {
    msg_header "Git Submodule Management"

    echo "  1) List submodules"
    echo "  2) Add submodule"
    echo "  3) Init & update all"
    echo "  4) Sync submodules"
    echo "  5) Remove submodule"
    echo "  6) Back"
    msg_line

    local choice
    read -rp "Enter choice [1-6]: " choice

    case "$choice" in
        1)
            msg_info "Submodule status:"
            msg_line
            git submodule status
            msg_line
            log_action "SUBMODULE_LIST" "Listed submodules"
            ;;
        2)
            local sub_url sub_path

            read -rp "Enter submodule URL: " sub_url

            if [[ -z "$sub_url" ]]; then
                msg_error "Submodule URL cannot be empty."
                return 1
            fi

            read -rp "Enter submodule path (optional, Enter for default): " sub_path

            if [[ -n "$sub_path" ]]; then
                msg_info "Adding submodule from '${sub_url}' at '${sub_path}'..."
                run_git submodule add "$sub_url" "$sub_path"
                log_action "SUBMODULE_ADD" "Added submodule ${sub_url} at ${sub_path}"
            else
                msg_info "Adding submodule from '${sub_url}'..."
                run_git submodule add "$sub_url"
                log_action "SUBMODULE_ADD" "Added submodule ${sub_url}"
            fi

            msg_success "Submodule added."
            ;;
        3)
            msg_info "Initializing and updating all submodules recursively..."
            run_git submodule update --init --recursive
            msg_success "All submodules initialized and updated."
            log_action "SUBMODULE_INIT_UPDATE" "Initialized and updated all submodules"
            ;;
        4)
            msg_info "Syncing all submodules recursively..."
            run_git submodule sync --recursive
            msg_success "Submodules synced."
            log_action "SUBMODULE_SYNC" "Synced all submodules"
            ;;
        5)
            msg_info "Current submodules:"
            msg_line
            git submodule status
            msg_line

            local sub_path
            read -rp "Enter submodule path to remove: " sub_path

            if [[ -z "$sub_path" ]]; then
                msg_error "Submodule path cannot be empty."
                return 1
            fi

            local confirm
            read -rp "Remove submodule '${sub_path}'? [y/N]: " confirm
            if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
                msg_info "Aborted."
                return 0
            fi

            msg_info "Deinitializing submodule '${sub_path}'..."
            run_git submodule deinit "$sub_path"

            msg_info "Removing submodule from working tree..."
            run_git rm "$sub_path"

            msg_warn "Remember to manually delete '.git/modules/${sub_path}' if it still exists."
            msg_success "Submodule '${sub_path}' removed."
            log_action "SUBMODULE_REMOVE" "Removed submodule ${sub_path}"
            ;;
        6) return 0 ;;
        *) msg_error "Invalid selection." ;;
    esac
}

# ================================
# Bisect helper
# ================================
bisect_helper() {
    msg_header "Git Bisect Helper"

    echo "  1) Start bisect"
    echo "  2) Mark current as good"
    echo "  3) Mark current as bad"
    echo "  4) Skip current"
    echo "  5) Show bisect log"
    echo "  6) Reset/stop bisect"
    echo "  7) Auto-bisect with test command"
    echo "  8) Back"
    msg_line

    local choice
    read -rp "Enter choice [1-8]: " choice

    case "$choice" in
        1)
            msg_info "Starting bisect session..."
            run_git bisect start

            local bad_ref
            read -rp "Known bad commit [HEAD]: " bad_ref
            bad_ref="${bad_ref:-HEAD}"

            run_git bisect bad "$bad_ref"
            msg_info "Marked '${bad_ref}' as bad."

            local good_ref
            read -rp "Known good commit (hash or tag): " good_ref

            if [[ -z "$good_ref" ]]; then
                msg_error "A known good commit is required."
                return 1
            fi

            run_git bisect good "$good_ref"
            msg_info "Marked '${good_ref}' as good."

            msg_line
            msg_success "Bisect started. Git will now checkout commits for you to test."
            msg_info "Current bisect status:"
            git bisect log 2>/dev/null | tail -5
            log_action "BISECT_START" "Started bisect: bad=${bad_ref} good=${good_ref}"
            ;;
        2)
            run_git bisect good
            msg_success "Current commit marked as good."
            msg_info "Current bisect status:"
            git bisect log 2>/dev/null | tail -3
            log_action "BISECT_GOOD" "Marked current commit as good"
            ;;
        3)
            run_git bisect bad
            msg_success "Current commit marked as bad."
            msg_info "Current bisect status:"
            git bisect log 2>/dev/null | tail -3
            log_action "BISECT_BAD" "Marked current commit as bad"
            ;;
        4)
            run_git bisect skip
            msg_warn "Current commit skipped."
            msg_info "Current bisect status:"
            git bisect log 2>/dev/null | tail -3
            log_action "BISECT_SKIP" "Skipped current commit"
            ;;
        5)
            msg_info "Bisect log:"
            msg_line
            git bisect log
            msg_line
            log_action "BISECT_LOG" "Viewed bisect log"
            ;;
        6)
            run_git bisect reset
            msg_success "Bisect session ended. Returned to original branch."
            log_action "BISECT_RESET" "Reset bisect session"
            ;;
        7)
            local test_cmd
            read -rp "Enter test command (exit 0 = good, non-zero = bad): " test_cmd

            if [[ -z "$test_cmd" ]]; then
                msg_error "Test command cannot be empty."
                return 1
            fi

            msg_info "Running auto-bisect with command: ${test_cmd}"
            run_git bisect run $test_cmd

            msg_line
            msg_success "Auto-bisect complete."
            msg_info "Bisect result:"
            git bisect log 2>/dev/null | tail -5
            log_action "BISECT_AUTO" "Auto-bisect with command: ${test_cmd}"
            ;;
        8) return 0 ;;
        *) msg_error "Invalid selection." ;;
    esac
}

# ================================
# Undo last action
# ================================
undo_last_action() {
    msg_header "Undo Last Action"

    msg_info "Recent reflog entries:"
    echo ""
    git reflog -10 --format="%h %gd %gs"
    echo ""

    msg_bold "What would you like to undo?"
    echo "  1) Undo last commit (keep changes staged)"
    echo "  2) Undo last commit (keep changes unstaged)"
    echo "  3) Undo last merge"
    echo "  4) Undo last pull"
    echo "  5) Restore to specific reflog entry"
    echo "  6) Back"
    echo ""

    local choice
    read -rp "Select option: " choice

    case "$choice" in
        1)
            msg_info "Undoing last commit (changes will remain staged)..."
            run_git reset --soft HEAD~1
            msg_success "Last commit undone. Changes are staged and ready to re-commit."
            log_action "UNDO" "Soft reset HEAD~1 (commit undone, changes staged)"
            ;;
        2)
            msg_info "Undoing last commit (changes will be unstaged)..."
            run_git reset HEAD~1
            msg_success "Last commit undone. Changes are in your working directory (unstaged)."
            log_action "UNDO" "Mixed reset HEAD~1 (commit undone, changes unstaged)"
            ;;
        3)
            if [[ -f "$(git rev-parse --git-dir)/MERGE_HEAD" ]]; then
                msg_info "Merge in progress detected. Aborting merge..."
                run_git merge --abort
                msg_success "Merge aborted successfully."
                log_action "UNDO" "Merge aborted (in-progress merge)"
            else
                msg_info "No merge in progress. Resetting to pre-merge state (ORIG_HEAD)..."
                run_git reset --merge ORIG_HEAD
                msg_success "Merge undone. Repository restored to pre-merge state."
                log_action "UNDO" "Reset --merge ORIG_HEAD (completed merge undone)"
            fi
            ;;
        4)
            msg_warn "This will discard all changes from the last pull (hard reset)."
            local confirm
            read -rp "Are you sure you want to undo the last pull? (y/N): " confirm
            if [[ "$confirm" =~ ^[Yy]$ ]]; then
                run_git reset --hard ORIG_HEAD
                msg_success "Last pull undone. Repository restored to pre-pull state."
                log_action "UNDO" "Hard reset ORIG_HEAD (pull undone)"
            else
                msg_info "Undo pull cancelled."
            fi
            ;;
        5)
            msg_info "Reflog entries:"
            echo ""
            local i=0
            local refs=()
            while IFS= read -r line; do
                echo "  ${_c_bold}${i})${_c_reset} ${line}"
                local ref
                ref=$(echo "$line" | awk '{print $1}')
                refs+=("$ref")
                ((i++))
            done < <(git reflog -10 --format="%h %gd %gs")
            echo ""

            local entry_num
            read -rp "Enter entry number to restore to: " entry_num

            if [[ ! "$entry_num" =~ ^[0-9]+$ ]] || [[ "$entry_num" -ge "${#refs[@]}" ]]; then
                msg_error "Invalid entry number."
                return 1
            fi

            local target_ref="${refs[$entry_num]}"
            msg_warn "This will hard reset to ${target_ref}. All uncommitted changes will be lost."
            local confirm
            read -rp "Are you sure? (y/N): " confirm
            if [[ "$confirm" =~ ^[Yy]$ ]]; then
                run_git reset --hard "$target_ref"
                msg_success "Repository restored to reflog entry ${entry_num} (${target_ref})."
                log_action "UNDO" "Hard reset to reflog entry ${entry_num} (${target_ref})"
            else
                msg_info "Restore cancelled."
            fi
            ;;
        6) return 0 ;;
        *) msg_error "Invalid option." ;;
    esac
}

# ================================
# Auto-backup branch
# ================================
auto_backup_branch() {
    local operation="${1:-manual}"
    local current_branch
    current_branch=$(git branch --show-current)

    if [[ -z "$current_branch" ]]; then
        msg_error "Cannot determine current branch (detached HEAD?)."
        return 1
    fi

    local timestamp
    timestamp=$(date '+%Y%m%d-%H%M%S')
    local backup_name="backup/${current_branch}-${timestamp}"

    msg_info "Creating backup branch before ${operation}..."
    run_git branch "$backup_name"
    msg_success "Backup created: ${backup_name}"
    log_action "BACKUP" "${backup_name}"
}

list_backups() {
    msg_header "Backup Branches"

    local backups
    backups=$(git branch --list "backup/*")

    if [[ -z "$backups" ]]; then
        msg_info "No backup branches found."
    else
        echo "$backups"
    fi
}

# ================================
# Git hooks manager
# ================================
hooks_manager() {
    local git_dir
    git_dir=$(git rev-parse --git-dir 2>/dev/null)

    if [[ ! -d "$git_dir" ]]; then
        msg_error "Not inside a git repository."
        return 1
    fi

    local hooks_dir="${git_dir}/hooks"

    msg_header "Git Hooks Manager"
    echo "  1) List hooks"
    echo "  2) Enable/disable a hook"
    echo "  3) Create pre-commit hook"
    echo "  4) Create commit-msg hook"
    echo "  5) Create pre-push hook"
    echo "  6) Edit a hook"
    echo "  7) Back"
    echo ""

    local choice
    read -rp "Select option: " choice

    case "$choice" in
        1)
            msg_bold "Installed Hooks"
            local found=false
            for hook_file in "$hooks_dir"/*; do
                [[ ! -f "$hook_file" ]] && continue
                local bname
                bname=$(basename "$hook_file")
                [[ "$bname" == *.sample ]] && continue
                found=true
                if [[ -x "$hook_file" ]]; then
                    echo "  ${_c_green}[enabled]${_c_reset}  ${bname}"
                else
                    echo "  ${_c_red}[disabled]${_c_reset} ${bname}"
                fi
            done
            if [[ "$found" == false ]]; then
                msg_info "No custom hooks installed."
            fi
            ;;
        2)
            local hook_files=()
            local hook_names=()
            local i=0
            for hook_file in "$hooks_dir"/*; do
                [[ ! -f "$hook_file" ]] && continue
                local bname
                bname=$(basename "$hook_file")
                [[ "$bname" == *.sample ]] && continue
                hook_files+=("$hook_file")
                hook_names+=("$bname")
                if [[ -x "$hook_file" ]]; then
                    echo "  ${_c_bold}${i})${_c_reset} ${_c_green}[enabled]${_c_reset}  ${bname}"
                else
                    echo "  ${_c_bold}${i})${_c_reset} ${_c_red}[disabled]${_c_reset} ${bname}"
                fi
                ((i++))
            done

            if [[ ${#hook_files[@]} -eq 0 ]]; then
                msg_info "No custom hooks to toggle."
                return 0
            fi

            echo ""
            local hook_num
            read -rp "Select hook to toggle: " hook_num

            if [[ ! "$hook_num" =~ ^[0-9]+$ ]] || [[ "$hook_num" -ge "${#hook_files[@]}" ]]; then
                msg_error "Invalid selection."
                return 1
            fi

            local target="${hook_files[$hook_num]}"
            local target_name="${hook_names[$hook_num]}"

            if [[ -x "$target" ]]; then
                chmod -x "$target"
                msg_success "Hook '${target_name}' disabled."
                log_action "HOOKS" "Disabled hook: ${target_name}"
            else
                chmod +x "$target"
                msg_success "Hook '${target_name}' enabled."
                log_action "HOOKS" "Enabled hook: ${target_name}"
            fi
            ;;
        3)
            msg_bold "Create Pre-Commit Hook"
            echo "  a) Lint check"
            echo "  b) No-commit patterns"
            echo "  c) File size check"
            echo "  d) Custom (open in editor)"
            echo ""

            local template
            read -rp "Select template: " template

            local hook_path="${hooks_dir}/pre-commit"
            case "$template" in
                a)
                    local lint_cmd
                    read -rp "Lint command [npm run lint]: " lint_cmd
                    lint_cmd="${lint_cmd:-npm run lint}"

                    cat > "$hook_path" << HOOKEOF
#!/bin/bash
# Pre-commit hook: Lint check — generated by git-connect
echo "Running lint check..."
${lint_cmd}
exit_code=\$?
if [ \$exit_code -ne 0 ]; then
    echo "ERROR: Lint check failed. Fix errors before committing."
    exit 1
fi
echo "Lint check passed."
exit 0
HOOKEOF
                    ;;
                b)
                    msg_info "Select patterns to check for:"
                    echo "  Enter comma-separated: TODO, FIXME, debugger, console.log"
                    local patterns_input
                    read -rp "Patterns [TODO,FIXME,debugger,console.log]: " patterns_input
                    patterns_input="${patterns_input:-TODO,FIXME,debugger,console.log}"

                    local grep_pattern=""
                    IFS=',' read -ra pattern_arr <<< "$patterns_input"
                    for p in "${pattern_arr[@]}"; do
                        p=$(echo "$p" | xargs)
                        if [[ -n "$grep_pattern" ]]; then
                            grep_pattern="${grep_pattern}|${p}"
                        else
                            grep_pattern="$p"
                        fi
                    done

                    cat > "$hook_path" << HOOKEOF
#!/bin/bash
# Pre-commit hook: No-commit pattern check — generated by git-connect
STAGED_FILES=\$(git diff --cached --name-only --diff-filter=ACM)
[ -z "\$STAGED_FILES" ] && exit 0
PATTERN="${grep_pattern}"
FOUND=0
for FILE in \$STAGED_FILES; do
    if grep -nE "\$PATTERN" "\$FILE" 2>/dev/null; then
        echo "WARNING: Found blocked pattern in \$FILE"
        FOUND=1
    fi
done
if [ \$FOUND -ne 0 ]; then
    echo "ERROR: Blocked patterns found. Remove them or use --no-verify."
    exit 1
fi
exit 0
HOOKEOF
                    ;;
                c)
                    local max_size
                    read -rp "Max file size in bytes [1048576 (1MB)]: " max_size
                    max_size="${max_size:-1048576}"

                    cat > "$hook_path" << HOOKEOF
#!/bin/bash
# Pre-commit hook: File size check — generated by git-connect
MAX_SIZE=${max_size}
STAGED_FILES=\$(git diff --cached --name-only --diff-filter=ACM)
OVERSIZED=0
for FILE in \$STAGED_FILES; do
    if [ -f "\$FILE" ]; then
        FILE_SIZE=\$(wc -c < "\$FILE")
        if [ "\$FILE_SIZE" -gt "\$MAX_SIZE" ]; then
            echo "WARNING: \$FILE is \$FILE_SIZE bytes (limit: \$MAX_SIZE)"
            OVERSIZED=1
        fi
    fi
done
if [ \$OVERSIZED -ne 0 ]; then
    echo "ERROR: Staged files exceed size limit. Use --no-verify to bypass."
    exit 1
fi
exit 0
HOOKEOF
                    ;;
                d)
                    cat > "$hook_path" << 'HOOKEOF'
#!/bin/bash
# Pre-commit hook — generated by git-connect
# Add your pre-commit logic here
exit 0
HOOKEOF
                    local editor="${EDITOR:-vi}"
                    "$editor" "$hook_path"
                    ;;
                *) msg_error "Invalid template."; return 1 ;;
            esac

            chmod +x "$hook_path"
            msg_success "Pre-commit hook created and enabled."
            log_action "HOOKS" "Created pre-commit hook (template: ${template})"
            ;;
        4)
            msg_bold "Create Commit-Msg Hook"
            echo "  a) Conventional commit format enforcer"
            echo "  b) Minimum length check"
            echo "  c) Ticket/issue number required"
            echo "  d) Custom (open in editor)"
            echo ""

            local template
            read -rp "Select template: " template

            local hook_path="${hooks_dir}/commit-msg"
            case "$template" in
                a)
                    cat > "$hook_path" << 'HOOKEOF'
#!/bin/bash
# Commit-msg hook: Conventional commit enforcer — generated by git-connect
COMMIT_MSG=$(cat "$1")
PATTERN="^(feat|fix|docs|style|refactor|test|chore|perf|ci|build|revert)(\(.+\))?(!)?: .+"
if ! echo "$COMMIT_MSG" | grep -qE "$PATTERN"; then
    echo "ERROR: Commit message does not follow conventional commit format."
    echo "Expected: type(scope): description"
    echo "Types: feat, fix, docs, style, refactor, test, chore, perf, ci, build, revert"
    exit 1
fi
exit 0
HOOKEOF
                    ;;
                b)
                    local min_len
                    read -rp "Minimum commit message length [10]: " min_len
                    min_len="${min_len:-10}"

                    cat > "$hook_path" << HOOKEOF
#!/bin/bash
# Commit-msg hook: Min length check — generated by git-connect
COMMIT_MSG=\$(cat "\$1")
MSG_LEN=\${#COMMIT_MSG}
if [ "\$MSG_LEN" -lt ${min_len} ]; then
    echo "ERROR: Commit message too short (\${MSG_LEN} chars, min: ${min_len})."
    exit 1
fi
exit 0
HOOKEOF
                    ;;
                c)
                    local ticket_pattern
                    read -rp "Ticket pattern regex [e.g. JIRA-[0-9]+]: " ticket_pattern
                    ticket_pattern="${ticket_pattern:-[A-Z]+-[0-9]+}"

                    cat > "$hook_path" << HOOKEOF
#!/bin/bash
# Commit-msg hook: Ticket number required — generated by git-connect
COMMIT_MSG=\$(cat "\$1")
if ! echo "\$COMMIT_MSG" | grep -qE "${ticket_pattern}"; then
    echo "ERROR: Commit message must include a ticket number (${ticket_pattern})."
    exit 1
fi
exit 0
HOOKEOF
                    ;;
                d)
                    cat > "$hook_path" << 'HOOKEOF'
#!/bin/bash
# Commit-msg hook — generated by git-connect
COMMIT_MSG=$(cat "$1")
# Add your validation logic here
exit 0
HOOKEOF
                    local editor="${EDITOR:-vi}"
                    "$editor" "$hook_path"
                    ;;
                *) msg_error "Invalid template."; return 1 ;;
            esac

            chmod +x "$hook_path"
            msg_success "Commit-msg hook created and enabled."
            log_action "HOOKS" "Created commit-msg hook (template: ${template})"
            ;;
        5)
            msg_bold "Create Pre-Push Hook"
            echo "  a) Run tests before push"
            echo "  b) Prevent push to main/master"
            echo "  c) Custom (open in editor)"
            echo ""

            local template
            read -rp "Select template: " template

            local hook_path="${hooks_dir}/pre-push"
            case "$template" in
                a)
                    local test_cmd
                    read -rp "Test command [npm test]: " test_cmd
                    test_cmd="${test_cmd:-npm test}"

                    cat > "$hook_path" << HOOKEOF
#!/bin/bash
# Pre-push hook: Run tests — generated by git-connect
echo "Running tests before push..."
${test_cmd}
if [ \$? -ne 0 ]; then
    echo "ERROR: Tests failed. Push aborted."
    exit 1
fi
echo "All tests passed."
exit 0
HOOKEOF
                    ;;
                b)
                    cat > "$hook_path" << HOOKEOF
#!/bin/bash
# Pre-push hook: Protect branches — generated by git-connect
CURRENT_BRANCH=\$(git branch --show-current)
for BRANCH in main master; do
    if [ "\$CURRENT_BRANCH" = "\$BRANCH" ]; then
        echo "ERROR: Direct push to '\$BRANCH' is not allowed."
        echo "Create a feature branch and open a pull request."
        exit 1
    fi
done
exit 0
HOOKEOF
                    ;;
                c)
                    cat > "$hook_path" << 'HOOKEOF'
#!/bin/bash
# Pre-push hook — generated by git-connect
# $1 = remote name, $2 = remote URL
exit 0
HOOKEOF
                    local editor="${EDITOR:-vi}"
                    "$editor" "$hook_path"
                    ;;
                *) msg_error "Invalid template."; return 1 ;;
            esac

            chmod +x "$hook_path"
            msg_success "Pre-push hook created and enabled."
            log_action "HOOKS" "Created pre-push hook (template: ${template})"
            ;;
        6)
            local hook_files=()
            local hook_names=()
            local i=0
            for hook_file in "$hooks_dir"/*; do
                [[ ! -f "$hook_file" ]] && continue
                local bname
                bname=$(basename "$hook_file")
                [[ "$bname" == *.sample ]] && continue
                hook_files+=("$hook_file")
                hook_names+=("$bname")
                echo "  ${_c_bold}${i})${_c_reset} ${bname}"
                ((i++))
            done

            if [[ ${#hook_files[@]} -eq 0 ]]; then
                msg_info "No custom hooks to edit."
                return 0
            fi

            echo ""
            local hook_num
            read -rp "Select hook to edit: " hook_num

            if [[ ! "$hook_num" =~ ^[0-9]+$ ]] || [[ "$hook_num" -ge "${#hook_files[@]}" ]]; then
                msg_error "Invalid selection."
                return 1
            fi

            local target="${hook_files[$hook_num]}"
            local target_name="${hook_names[$hook_num]}"
            local editor="${EDITOR:-vi}"

            msg_info "Opening '${target_name}' in ${editor}..."
            "$editor" "$target"
            log_action "HOOKS" "Edited hook: ${target_name}"
            ;;
        7) return 0 ;;
        *) msg_error "Invalid option." ;;
    esac
}

# ================================
# PR/Issue helper (gh CLI)
# ================================
pr_helper() {
    msg_header "PR & Issue Helper (gh CLI)"

    if ! command -v gh &>/dev/null; then
        msg_error "GitHub CLI (gh) is not installed."
        msg_info "Install: https://cli.github.com/"
        return 1
    fi

    if ! gh auth status &>/dev/null; then
        msg_error "Not authenticated. Run: gh auth login"
        return 1
    fi

    echo "  1) Create pull request"
    echo "  2) List open PRs"
    echo "  3) View PR details"
    echo "  4) Check CI status"
    echo "  5) List issues"
    echo "  6) Create issue"
    echo "  7) Back"
    echo ""
    local choice
    read -rp "Select option: " choice

    case "$choice" in
        1)
            local title body base
            read -rp "PR title: " title
            if [[ -z "$title" ]]; then
                msg_error "Title cannot be empty."
                return 1
            fi

            local use_editor
            read -rp "Write body inline or open editor? (i)nline / (e)ditor [i]: " use_editor
            use_editor="${use_editor:-i}"

            if [[ "$use_editor" == "e" ]]; then
                body=""
            else
                echo "Enter PR body (press Enter twice to finish):"
                local body_lines="" prev_empty=false
                while IFS= read -rp "> " line; do
                    if [[ -z "$line" ]]; then
                        if [[ "$prev_empty" == true ]]; then break; fi
                        prev_empty=true
                        body_lines+=$'\n'
                    else
                        prev_empty=false
                        body_lines+="${line}"$'\n'
                    fi
                done
                body="$body_lines"
            fi

            read -rp "Base branch [main]: " base
            base="${base:-main}"

            msg_info "Creating pull request..."
            if [[ "$use_editor" == "e" ]]; then
                gh pr create --title "$title" --base "$base" --editor
            elif [[ -n "$body" ]]; then
                gh pr create --title "$title" --body "$body" --base "$base"
            else
                gh pr create --title "$title" --body "" --base "$base"
            fi
            msg_success "Pull request created."
            log_action "PR_CREATE" "title='$title' base='$base'"
            ;;
        2)
            msg_info "Open pull requests:"
            msg_line
            gh pr list
            log_action "PR_LIST" "listed open PRs"
            ;;
        3)
            local pr_number
            read -rp "Enter PR number: " pr_number
            if [[ -z "$pr_number" ]]; then
                msg_error "PR number is required."
                return 1
            fi
            msg_line
            gh pr view "$pr_number"
            log_action "PR_VIEW" "viewed PR #$pr_number"
            ;;
        4)
            local ci_target
            read -rp "Enter PR number (leave empty for current branch): " ci_target
            msg_info "Checking CI status..."
            msg_line
            if [[ -n "$ci_target" ]]; then
                gh pr checks "$ci_target"
            else
                gh pr checks
            fi
            log_action "PR_CI_CHECK" "target='${ci_target:-current branch}'"
            ;;
        5)
            msg_info "Open issues:"
            msg_line
            gh issue list
            log_action "ISSUE_LIST" "listed open issues"
            ;;
        6)
            local title body
            read -rp "Issue title: " title
            if [[ -z "$title" ]]; then
                msg_error "Title cannot be empty."
                return 1
            fi

            echo "Enter issue body (press Enter twice to finish):"
            local issue_body="" prev_empty=false
            while IFS= read -rp "> " line; do
                if [[ -z "$line" ]]; then
                    if [[ "$prev_empty" == true ]]; then break; fi
                    prev_empty=true
                    issue_body+=$'\n'
                else
                    prev_empty=false
                    issue_body+="${line}"$'\n'
                fi
            done

            gh issue create --title "$title" --body "$issue_body"
            msg_success "Issue created."
            log_action "ISSUE_CREATE" "title='$title'"
            ;;
        7) return 0 ;;
        *) msg_warn "Invalid option." ;;
    esac
}

# ================================
# Changelog generator
# ================================
changelog_generator() {
    msg_header "Changelog Generator"

    echo "  1) Generate from tags (between two tags)"
    echo "  2) Generate from date range"
    echo "  3) Generate from last tag to HEAD"
    echo "  4) Full changelog (all tags)"
    echo "  5) Back"
    echo ""
    local choice
    read -rp "Select option: " choice

    case "$choice" in
        1) _changelog_between_tags ;;
        2) _changelog_date_range ;;
        3) _changelog_last_tag_to_head ;;
        4) _changelog_full ;;
        5) return 0 ;;
        *) msg_warn "Invalid option." ;;
    esac
}

# Group raw commit lines by conventional commit type
_changelog_group_commits() {
    local -a feat=() fix=() docs=() style=() refactor=() perf=() test=() build=() ci=() chore=() other=()
    local line

    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        if [[ "$line" =~ ^-\ feat ]]; then feat+=("$line")
        elif [[ "$line" =~ ^-\ fix ]]; then fix+=("$line")
        elif [[ "$line" =~ ^-\ docs ]]; then docs+=("$line")
        elif [[ "$line" =~ ^-\ style ]]; then style+=("$line")
        elif [[ "$line" =~ ^-\ refactor ]]; then refactor+=("$line")
        elif [[ "$line" =~ ^-\ perf ]]; then perf+=("$line")
        elif [[ "$line" =~ ^-\ test ]]; then test+=("$line")
        elif [[ "$line" =~ ^-\ build ]]; then build+=("$line")
        elif [[ "$line" =~ ^-\ ci ]]; then ci+=("$line")
        elif [[ "$line" =~ ^-\ chore ]]; then chore+=("$line")
        else other+=("$line")
        fi
    done

    local has_conventional=false
    [[ ${#feat[@]} -gt 0 || ${#fix[@]} -gt 0 || ${#docs[@]} -gt 0 || ${#refactor[@]} -gt 0 || ${#perf[@]} -gt 0 || ${#chore[@]} -gt 0 ]] && has_conventional=true

    if [[ "$has_conventional" == false ]]; then
        for line in "${other[@]}"; do echo "$line"; done
        return
    fi

    _changelog_section "Features" "${feat[@]}"
    _changelog_section "Bug Fixes" "${fix[@]}"
    _changelog_section "Documentation" "${docs[@]}"
    _changelog_section "Styles" "${style[@]}"
    _changelog_section "Refactoring" "${refactor[@]}"
    _changelog_section "Performance" "${perf[@]}"
    _changelog_section "Tests" "${test[@]}"
    _changelog_section "Build" "${build[@]}"
    _changelog_section "CI" "${ci[@]}"
    _changelog_section "Chores" "${chore[@]}"
    _changelog_section "Other" "${other[@]}"
}

_changelog_section() {
    local heading="$1"; shift
    local lines=("$@")
    [[ ${#lines[@]} -eq 0 ]] && return
    echo ""
    echo "### $heading"
    echo ""
    for line in "${lines[@]}"; do echo "$line"; done
}

_changelog_save() {
    local content="$1"
    local save_path
    read -rp "Save to [CHANGELOG.md]: " save_path
    save_path="${save_path:-CHANGELOG.md}"

    if [[ -f "$save_path" ]]; then
        local overwrite
        read -rp "File exists. Overwrite? (y/N): " overwrite
        if [[ "$overwrite" != "y" ]]; then
            msg_warn "Changelog not saved."
            return 1
        fi
    fi

    echo "$content" > "$save_path"
    msg_success "Changelog saved to $save_path"
}

_changelog_between_tags() {
    local start_tag end_tag
    msg_info "Available tags:"
    git tag --sort=-version:refname 2>/dev/null
    echo ""

    read -rp "Start tag (older): " start_tag
    read -rp "End tag (newer): " end_tag

    if [[ -z "$start_tag" || -z "$end_tag" ]]; then
        msg_error "Both tags are required."
        return 1
    fi

    local raw_log
    raw_log=$(git log --pretty=format:"- %s (%h)" "$start_tag".."$end_tag" 2>/dev/null)

    if [[ -z "$raw_log" ]]; then
        msg_warn "No commits found between $start_tag and $end_tag."
        return 0
    fi

    local grouped
    grouped=$(echo "$raw_log" | _changelog_group_commits)

    local output="## ${end_tag}"$'\n'"$grouped"$'\n'

    echo ""
    msg_bold "Preview:"
    msg_line
    echo "$output"
    msg_line

    _changelog_save "$output"
    log_action "CHANGELOG" "generated between tags $start_tag..$end_tag"
}

_changelog_date_range() {
    local start_date end_date
    read -rp "Start date (YYYY-MM-DD): " start_date
    read -rp "End date (YYYY-MM-DD): " end_date

    if [[ -z "$start_date" || -z "$end_date" ]]; then
        msg_error "Both dates are required."
        return 1
    fi

    local raw_log
    raw_log=$(git log --pretty=format:"- %s (%h)" --after="$start_date" --before="$end_date" 2>/dev/null)

    if [[ -z "$raw_log" ]]; then
        msg_warn "No commits found between $start_date and $end_date."
        return 0
    fi

    local grouped
    grouped=$(echo "$raw_log" | _changelog_group_commits)
    local output="## Changes from $start_date to $end_date"$'\n'"$grouped"$'\n'

    echo ""
    msg_bold "Preview:"
    msg_line
    echo "$output"
    msg_line

    _changelog_save "$output"
    log_action "CHANGELOG" "generated for date range $start_date to $end_date"
}

_changelog_last_tag_to_head() {
    local latest_tag
    latest_tag=$(git describe --tags --abbrev=0 2>/dev/null)

    if [[ -z "$latest_tag" ]]; then
        msg_error "No tags found."
        return 1
    fi

    msg_info "Latest tag: $latest_tag"

    local raw_log
    raw_log=$(git log --pretty=format:"- %s (%h)" "$latest_tag"..HEAD 2>/dev/null)

    if [[ -z "$raw_log" ]]; then
        msg_warn "No commits found since $latest_tag."
        return 0
    fi

    local grouped
    grouped=$(echo "$raw_log" | _changelog_group_commits)
    local output="## Unreleased (since $latest_tag)"$'\n'"$grouped"$'\n'

    echo ""
    msg_bold "Preview:"
    msg_line
    echo "$output"
    msg_line

    _changelog_save "$output"
    log_action "CHANGELOG" "generated from $latest_tag to HEAD"
}

_changelog_full() {
    msg_info "Generating full changelog from all tags..."

    local -a tags
    mapfile -t tags < <(git tag --sort=-version:refname 2>/dev/null)

    if [[ ${#tags[@]} -eq 0 ]]; then
        msg_error "No tags found."
        return 1
    fi

    local output="" i raw_log grouped

    for (( i = 0; i < ${#tags[@]}; i++ )); do
        local current_tag="${tags[$i]}"
        if (( i + 1 < ${#tags[@]} )); then
            local prev_tag="${tags[$((i + 1))]}"
            raw_log=$(git log --pretty=format:"- %s (%h)" "$prev_tag".."$current_tag" 2>/dev/null)
        else
            raw_log=$(git log --pretty=format:"- %s (%h)" "$current_tag" 2>/dev/null)
        fi

        output+="## ${current_tag}"$'\n'
        if [[ -n "$raw_log" ]]; then
            grouped=$(echo "$raw_log" | _changelog_group_commits)
            output+="$grouped"$'\n'
        else
            output+=$'\n'"No changes."$'\n'
        fi
        output+=$'\n'
    done

    # Unreleased commits
    local unreleased
    unreleased=$(git log --pretty=format:"- %s (%h)" "${tags[0]}"..HEAD 2>/dev/null)
    if [[ -n "$unreleased" ]]; then
        local unreleased_grouped
        unreleased_grouped=$(echo "$unreleased" | _changelog_group_commits)
        output="## Unreleased"$'\n'"$unreleased_grouped"$'\n\n'"$output"
    fi

    echo ""
    msg_bold "Preview:"
    msg_line
    echo "$output"
    msg_line

    _changelog_save "$output"
    log_action "CHANGELOG" "generated full changelog (${#tags[@]} tags)"
}

# ================================
# Co-author support
# ================================
CO_AUTHORS=""

co_author_support() {
    local collab_file="$HOME/.git-connect-collaborators"

    msg_header "Co-Author Support"

    [[ ! -f "$collab_file" ]] && touch "$collab_file"

    echo "  1) Add co-author to next commit"
    echo "  2) Manage collaborator list"
    echo "  3) Back"
    echo ""
    local choice
    read -rp "Select option: " choice

    case "$choice" in
        1)
            local -a collaborators
            if [[ -s "$collab_file" ]]; then
                mapfile -t collaborators < "$collab_file"
            fi

            if [[ ${#collaborators[@]} -eq 0 ]]; then
                msg_warn "No collaborators in list. Enter manually or add first."
            else
                msg_bold "Collaborator List:"
                local idx=1
                for entry in "${collaborators[@]}"; do
                    echo "  ${idx}) $entry"
                    (( idx++ ))
                done
            fi

            echo ""
            msg_info "Enter number(s) separated by spaces, or type: Name <email>"
            local selection
            read -rp "Selection: " selection

            if [[ -z "$selection" ]]; then
                msg_warn "No co-author selected."
                return 0
            fi

            local -a selected_authors=()

            if [[ "$selection" =~ ^[0-9\ ]+$ ]]; then
                local num
                for num in $selection; do
                    if [[ $num -ge 1 && $num -le ${#collaborators[@]} ]]; then
                        selected_authors+=("Co-authored-by: ${collaborators[$((num - 1))]}")
                    else
                        msg_warn "Invalid number: $num (skipped)"
                    fi
                done
            else
                if [[ "$selection" =~ .+\ \<.+@.+\> ]]; then
                    selected_authors+=("Co-authored-by: $selection")
                else
                    msg_error "Invalid format. Expected: Name <email>"
                    return 1
                fi
            fi

            if [[ ${#selected_authors[@]} -eq 0 ]]; then
                msg_warn "No valid co-authors selected."
                return 0
            fi

            CO_AUTHORS=""
            for trailer in "${selected_authors[@]}"; do
                [[ -n "$CO_AUTHORS" ]] && CO_AUTHORS+=$'\n'
                CO_AUTHORS+="$trailer"
            done

            msg_success "Co-authors will be appended to your next commit message:"
            echo "$CO_AUTHORS" | while IFS= read -r line; do
                msg_dim "  $line"
            done
            log_action "CO_AUTHOR" "set co-authors"
            ;;
        2)
            echo ""
            echo "  a) View list"
            echo "  b) Add collaborator"
            echo "  c) Remove collaborator"
            echo "  d) Import from git log"
            echo "  e) Back"
            echo ""
            local sub
            read -rp "Select: " sub

            case "$sub" in
                a)
                    if [[ ! -s "$collab_file" ]]; then
                        msg_warn "Collaborator list is empty."
                    else
                        msg_bold "Saved Collaborators:"
                        msg_line
                        local idx=1
                        while IFS= read -r line; do
                            [[ -z "$line" ]] && continue
                            echo "  ${idx}) $line"
                            (( idx++ ))
                        done < "$collab_file"
                        msg_line
                    fi
                    ;;
                b)
                    local entry
                    read -rp "Enter collaborator (Name <email>): " entry
                    if [[ ! "$entry" =~ .+\ \<.+@.+\> ]]; then
                        msg_error "Invalid format. Expected: Name <email>"
                        return 1
                    fi
                    if grep -qFx "$entry" "$collab_file" 2>/dev/null; then
                        msg_warn "Collaborator already exists."
                        return 0
                    fi
                    echo "$entry" >> "$collab_file"
                    msg_success "Added: $entry"
                    log_action "CO_AUTHOR" "added collaborator: $entry"
                    ;;
                c)
                    if [[ ! -s "$collab_file" ]]; then
                        msg_warn "List is empty."
                        return 0
                    fi
                    local -a collaborators
                    mapfile -t collaborators < "$collab_file"
                    local idx=1
                    for entry in "${collaborators[@]}"; do
                        [[ -z "$entry" ]] && continue
                        echo "  ${idx}) $entry"
                        (( idx++ ))
                    done
                    local num
                    read -rp "Enter number to remove: " num
                    if [[ $num -ge 1 && $num -le ${#collaborators[@]} ]]; then
                        local removed="${collaborators[$((num - 1))]}"
                        unset 'collaborators[$((num - 1))]'
                        printf "%s\n" "${collaborators[@]}" | grep -v '^$' > "$collab_file"
                        msg_success "Removed: $removed"
                        log_action "CO_AUTHOR" "removed collaborator: $removed"
                    else
                        msg_error "Invalid number."
                    fi
                    ;;
                d)
                    msg_info "Scanning recent commits for unique authors..."
                    local -a authors
                    mapfile -t authors < <(git log --format="%aN <%aE>" -50 2>/dev/null | sort -u)

                    if [[ ${#authors[@]} -eq 0 ]]; then
                        msg_warn "No authors found."
                        return 0
                    fi

                    msg_bold "Authors found (last 50 commits):"
                    msg_line
                    local idx=1
                    for author in "${authors[@]}"; do
                        [[ -z "$author" ]] && continue
                        local marker=" "
                        grep -qFx "$author" "$collab_file" 2>/dev/null && marker="${_c_dim}(saved)${_c_reset}"
                        echo "  ${idx}) $author $marker"
                        (( idx++ ))
                    done
                    msg_line

                    msg_info "Enter numbers (space-separated) or 'all':"
                    local selection
                    read -rp "Selection: " selection

                    local count=0
                    if [[ "$selection" == "all" ]]; then
                        for author in "${authors[@]}"; do
                            [[ -z "$author" ]] && continue
                            if ! grep -qFx "$author" "$collab_file" 2>/dev/null; then
                                echo "$author" >> "$collab_file"
                                (( count++ ))
                            fi
                        done
                    else
                        for num in $selection; do
                            if [[ "$num" =~ ^[0-9]+$ && $num -ge 1 && $num -le ${#authors[@]} ]]; then
                                local author="${authors[$((num - 1))]}"
                                if ! grep -qFx "$author" "$collab_file" 2>/dev/null; then
                                    echo "$author" >> "$collab_file"
                                    (( count++ ))
                                fi
                            fi
                        done
                    fi
                    msg_success "Imported $count new collaborator(s)."
                    log_action "CO_AUTHOR" "imported $count collaborators from git log"
                    ;;
                e) return 0 ;;
                *) msg_warn "Invalid option." ;;
            esac
            ;;
        3) return 0 ;;
        *) msg_warn "Invalid option." ;;
    esac
}

# ================================
# Repo stats dashboard
# ================================
repo_stats_dashboard() {
    local label_width=24

    msg_header "Repository Statistics"

    local total_commits total_contributors top_contributors
    local local_branches remote_branches total_tags
    local repo_size current_branch first_commit last_commit
    local commits_week commits_month most_changed

    total_commits=$(git rev-list --count HEAD 2>/dev/null || echo "0")
    total_contributors=$(git shortlog -sn --no-merges 2>/dev/null | wc -l | tr -d ' ')
    top_contributors=$(git shortlog -sn --no-merges 2>/dev/null | head -5)
    local_branches=$(git branch 2>/dev/null | wc -l | tr -d ' ')
    remote_branches=$(git branch -r 2>/dev/null | wc -l | tr -d ' ')
    total_tags=$(git tag 2>/dev/null | wc -l | tr -d ' ')
    repo_size=$(du -sh .git 2>/dev/null | cut -f1)
    current_branch=$(git branch --show-current 2>/dev/null)
    first_commit=$(git log --reverse --format="%ai" 2>/dev/null | head -1)
    last_commit=$(git log -1 --format="%ai" 2>/dev/null)
    commits_week=$(git log --oneline --since="1 week ago" 2>/dev/null | wc -l | tr -d ' ')
    commits_month=$(git log --oneline --since="1 month ago" 2>/dev/null | wc -l | tr -d ' ')
    most_changed=$(git log --pretty=format: --name-only 2>/dev/null | sort | uniq -c | sort -rn | head -5)

    msg_bold "Overview"
    msg_line
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Current branch:" "${_c_green}${current_branch}${_c_reset}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Total commits:" "${_c_bold}${total_commits}${_c_reset}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Total contributors:" "${_c_bold}${total_contributors}${_c_reset}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Local branches:" "${local_branches}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Remote branches:" "${remote_branches}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Total tags:" "${total_tags}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Repository size:" "${repo_size}"
    echo ""

    msg_bold "Timeline"
    msg_line
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "First commit:" "${_c_dim}${first_commit}${_c_reset}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Last commit:" "${_c_dim}${last_commit}${_c_reset}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Commits this week:" "${_c_yellow}${commits_week}${_c_reset}"
    printf "  ${_c_cyan}%-${label_width}s${_c_reset} %s\n" "Commits this month:" "${_c_yellow}${commits_month}${_c_reset}"
    echo ""

    msg_bold "Top 5 Contributors"
    msg_line
    if [[ -n "$top_contributors" ]]; then
        while IFS= read -r line; do
            local count name
            count=$(echo "$line" | awk '{print $1}')
            name=$(echo "$line" | sed 's/^[[:space:]]*[0-9]*[[:space:]]*//')
            printf "  ${_c_yellow}%-30s${_c_reset} ${_c_dim}%s commits${_c_reset}\n" "$name" "$count"
        done <<< "$top_contributors"
    else
        msg_dim "  No contributors found"
    fi
    echo ""

    msg_bold "Most Changed Files (Top 5)"
    msg_line
    if [[ -n "$most_changed" ]]; then
        while IFS= read -r line; do
            line=$(echo "$line" | sed 's/^[[:space:]]*//')
            local fcount fname
            fcount=$(echo "$line" | awk '{print $1}')
            fname=$(echo "$line" | awk '{print $2}')
            if [[ -n "$fname" ]]; then
                printf "  ${_c_green}%-50s${_c_reset} ${_c_dim}%s changes${_c_reset}\n" "$fname" "$fcount"
            fi
        done <<< "$most_changed"
    else
        msg_dim "  No file change data available"
    fi
    echo ""

    log_action "STATS" "repository statistics dashboard viewed"
}

# ================================
# Blame viewer
# ================================
blame_viewer() {
    msg_header "Interactive Blame Viewer"

    local file
    read -rp "Enter file path: " file

    if [[ -z "$file" ]]; then
        msg_warn "No file path provided."
        return 1
    fi

    if [[ ! -f "$file" ]]; then
        msg_error "File not found: $file"
        return 1
    fi

    echo ""
    msg_bold "Blame Options"
    echo "  1) Full blame"
    echo "  2) Blame specific line range"
    echo "  3) Blame ignoring whitespace"
    echo "  4) Blame showing email"
    echo "  5) Back"
    echo ""

    local choice
    read -rp "Select option [1-5]: " choice

    case "$choice" in
        1)
            msg_info "Running full blame on ${file}..."
            echo ""
            git blame "$file" 2>/dev/null | while IFS= read -r line; do
                local bhash bauthor bdate blinenum bcontent
                bhash=$(echo "$line" | awk '{print $1}')
                bauthor=$(echo "$line" | sed -n 's/^[^ ]* *(\([^0-9]*\)[0-9].*/\1/p' | sed 's/[[:space:]]*$//')
                bdate=$(echo "$line" | grep -oP '\d{4}-\d{2}-\d{2}')
                blinenum=$(echo "$line" | grep -oP '\s+\d+\)' | tr -d ' )')
                bcontent=$(echo "$line" | sed 's/.*) //')
                printf "${_c_cyan}%-10s${_c_reset} ${_c_yellow}%-20s${_c_reset} ${_c_dim}%-12s${_c_reset} ${_c_bold}%4s${_c_reset} %s\n" \
                    "$bhash" "$bauthor" "$bdate" "$blinenum" "$bcontent"
            done
            ;;
        2)
            local start_line end_line
            read -rp "Start line: " start_line
            read -rp "End line: " end_line

            if [[ -z "$start_line" || -z "$end_line" ]]; then
                msg_warn "Both start and end lines are required."
                return 1
            fi

            msg_info "Blaming lines ${start_line}-${end_line} of ${file}..."
            echo ""
            git blame -L "${start_line},${end_line}" "$file" 2>/dev/null
            ;;
        3)
            msg_info "Running blame (ignoring whitespace) on ${file}..."
            echo ""
            git blame -w "$file" 2>/dev/null
            ;;
        4)
            msg_info "Running blame (showing email) on ${file}..."
            echo ""
            git blame -e "$file" 2>/dev/null
            ;;
        5) return 0 ;;
        *) msg_warn "Invalid option."; return 1 ;;
    esac

    echo ""
    local commit_hash
    read -rp "Enter commit hash for full details (or Enter to go back): " commit_hash

    if [[ -n "$commit_hash" ]]; then
        echo ""
        msg_info "Showing details for commit ${commit_hash}..."
        msg_line
        git show --stat "$commit_hash" 2>/dev/null || msg_error "Invalid commit hash: ${commit_hash}"
    fi

    log_action "BLAME" "$file"
}

# ================================
# Enhanced diff viewer
# ================================
diff_viewer() {
    msg_header "Enhanced Diff Viewer"

    local diff_tool
    if command -v delta &>/dev/null; then
        diff_tool="delta"
        msg_dim "Using delta for enhanced diff output"
    elif command -v diff-so-fancy &>/dev/null; then
        diff_tool="diff-so-fancy"
        msg_dim "Using diff-so-fancy for enhanced diff output"
    else
        diff_tool="builtin"
        msg_dim "Using built-in colored diff output"
    fi

    echo ""
    msg_bold "Diff Options"
    echo "  1) Staged changes"
    echo "  2) Unstaged changes"
    echo "  3) Between commits"
    echo "  4) Between branches"
    echo "  5) Specific file diff"
    echo "  6) Back"
    echo ""

    local choice
    read -rp "Select option [1-6]: " choice

    [[ "$choice" == "6" ]] && return 0

    local word_diff_flag=""
    local word_diff_answer
    read -rp "Show word-level diff? (y/N): " word_diff_answer
    [[ "$word_diff_answer" =~ ^[Yy]$ ]] && word_diff_flag="--word-diff"

    case "$choice" in
        1)
            msg_info "Showing staged changes..."
            _diff_render "git diff --staged ${word_diff_flag}" "$diff_tool"
            log_action "DIFF_VIEWER" "staged changes"
            ;;
        2)
            msg_info "Showing unstaged changes..."
            _diff_render "git diff ${word_diff_flag}" "$diff_tool"
            log_action "DIFF_VIEWER" "unstaged changes"
            ;;
        3)
            local hash1 hash2
            read -rp "First commit hash: " hash1
            read -rp "Second commit hash: " hash2
            if [[ -z "$hash1" || -z "$hash2" ]]; then
                msg_warn "Both commit hashes are required."
                return 1
            fi
            msg_info "Showing diff between ${hash1} and ${hash2}..."
            _diff_render "git diff ${word_diff_flag} ${hash1} ${hash2}" "$diff_tool"
            log_action "DIFF_VIEWER" "between commits ${hash1}..${hash2}"
            ;;
        4)
            msg_info "Available branches:"
            git branch -a 2>/dev/null
            echo ""
            local branch1 branch2
            read -rp "First branch: " branch1
            read -rp "Second branch: " branch2
            if [[ -z "$branch1" || -z "$branch2" ]]; then
                msg_warn "Both branch names are required."
                return 1
            fi
            msg_info "Showing diff between ${branch1} and ${branch2}..."
            _diff_render "git diff ${word_diff_flag} ${branch1}..${branch2}" "$diff_tool"
            log_action "DIFF_VIEWER" "between branches ${branch1}..${branch2}"
            ;;
        5)
            local diff_file
            read -rp "Enter file path: " diff_file
            if [[ -z "$diff_file" ]]; then
                msg_warn "No file path provided."
                return 1
            fi
            echo ""
            echo "  1) Staged"
            echo "  2) Unstaged"
            echo "  3) Last commit"
            local diff_type
            read -rp "Select diff type [1-3]: " diff_type
            case "$diff_type" in
                1) _diff_render "git diff --staged ${word_diff_flag} -- ${diff_file}" "$diff_tool" ;;
                2) _diff_render "git diff ${word_diff_flag} -- ${diff_file}" "$diff_tool" ;;
                3) _diff_render "git diff ${word_diff_flag} HEAD~1 HEAD -- ${diff_file}" "$diff_tool" ;;
                *) msg_warn "Invalid diff type." ;;
            esac
            log_action "DIFF_VIEWER" "file diff ${diff_file}"
            ;;
        *) msg_warn "Invalid option." ;;
    esac
}

_diff_render() {
    local diff_cmd="$1"
    local tool="$2"

    case "$tool" in
        delta)
            eval "${diff_cmd} --color=always" 2>/dev/null | delta
            ;;
        diff-so-fancy)
            eval "${diff_cmd} --color=always" 2>/dev/null | diff-so-fancy
            ;;
        builtin)
            msg_bold "Summary"
            msg_line
            eval "${diff_cmd} --color=always --stat" 2>/dev/null
            echo ""
            msg_bold "Full Diff"
            msg_line
            eval "${diff_cmd} --color=always" 2>/dev/null
            ;;
    esac
}

# ================================
# v5.0 — UX / Navigation
# ================================
##############################################################################
# category_menu — Grouped category menu replacing the flat 34-item list
#   Sets global MENU_ACTION to the original action number (1-34).
##############################################################################
category_menu() {
    local cat_choice=""
    local sub_choice=""

    while true; do
        echo ""
        msg_header "Git-Connect Menu"

        show_recent_commands
        if [[ -n "$MENU_ACTION" ]]; then
            return 0
        fi

        echo ""
        msg_bold "  Select a category:"
        echo ""
        echo "    ${_c_green}1${_c_reset}) Push & Pull"
        echo "    ${_c_green}2${_c_reset}) Branches & Merging"
        echo "    ${_c_green}3${_c_reset}) History & Diff"
        echo "    ${_c_green}4${_c_reset}) Advanced Git"
        echo "    ${_c_green}5${_c_reset}) Collaboration"
        echo "    ${_c_green}6${_c_reset}) Tools & Settings"
        echo ""
        echo "    ${_c_dim}q) Quit${_c_reset}"
        msg_line

        read -rp "  Category [1-6]: " cat_choice

        case "$cat_choice" in
            q|Q)
                MENU_ACTION="q"
                return 0
                ;;
            1) _submenu_push_pull ;;
            2) _submenu_branches_merging ;;
            3) _submenu_history_diff ;;
            4) _submenu_advanced_git ;;
            5) _submenu_collaboration ;;
            6) _submenu_tools_settings ;;
            *)
                msg_warn "Invalid selection. Please choose 1-6."
                continue
                ;;
        esac

        # If a sub-menu set MENU_ACTION, we are done
        if [[ -n "$MENU_ACTION" ]]; then
            return 0
        fi
        # Otherwise the user chose "back", so loop to top-level again
    done
}

##############################################################################
# Sub-menu helpers — each displays items and sets MENU_ACTION or leaves it
# empty if the user chose "back".
##############################################################################

_submenu_push_pull() {
    local choice=""
    MENU_ACTION=""

    echo ""
    msg_bold "  Push & Pull"
    echo ""
    echo "    ${_c_green}1${_c_reset}) Push to remote"
    echo "    ${_c_green}2${_c_reset}) Force push"
    echo "    ${_c_green}3${_c_reset}) Create branch & push"
    echo "    ${_c_green}4${_c_reset}) Check diff before push"
    echo "    ${_c_green}5${_c_reset}) Pull from remote"
    echo "    ${_c_green}6${_c_reset}) Clone a repository"
    echo "    ${_c_green}7${_c_reset}) Sync fork with upstream"
    echo ""
    echo "    ${_c_dim}b) Back to categories${_c_reset}"
    msg_line

    read -rp "  Choice: " choice

    case "$choice" in
        1) MENU_ACTION=1  ;;
        2) MENU_ACTION=2  ;;
        3) MENU_ACTION=3  ;;
        4) MENU_ACTION=4  ;;
        5) MENU_ACTION=5  ;;
        6) MENU_ACTION=9  ;;
        7) MENU_ACTION=10 ;;
        b|B) MENU_ACTION="" ;;
        *)
            msg_warn "Invalid selection."
            MENU_ACTION=""
            ;;
    esac
}

_submenu_branches_merging() {
    local choice=""
    MENU_ACTION=""

    echo ""
    msg_bold "  Branches & Merging"
    echo ""
    echo "    ${_c_green}1${_c_reset}) Merge branches"
    echo "    ${_c_green}2${_c_reset}) Branch management"
    echo "    ${_c_green}3${_c_reset}) Cherry-pick commits"
    echo "    ${_c_green}4${_c_reset}) Interactive rebase"
    echo "    ${_c_green}5${_c_reset}) Worktree management"
    echo ""
    echo "    ${_c_dim}b) Back to categories${_c_reset}"
    msg_line

    read -rp "  Choice: " choice

    case "$choice" in
        1) MENU_ACTION=6  ;;
        2) MENU_ACTION=12 ;;
        3) MENU_ACTION=18 ;;
        4) MENU_ACTION=22 ;;
        5) MENU_ACTION=23 ;;
        b|B) MENU_ACTION="" ;;
        *)
            msg_warn "Invalid selection."
            MENU_ACTION=""
            ;;
    esac
}

_submenu_history_diff() {
    local choice=""
    MENU_ACTION=""

    echo ""
    msg_bold "  History & Diff"
    echo ""
    echo "    ${_c_green}1${_c_reset}) Full diff view"
    echo "    ${_c_green}2${_c_reset}) Commit history / log"
    echo "    ${_c_green}3${_c_reset}) Amend last commit"
    echo "    ${_c_green}4${_c_reset}) Bisect (find bad commit)"
    echo "    ${_c_green}5${_c_reset}) Blame (line-level history)"
    echo "    ${_c_green}6${_c_reset}) Diff viewer"
    echo ""
    echo "    ${_c_dim}b) Back to categories${_c_reset}"
    msg_line

    read -rp "  Choice: " choice

    case "$choice" in
        1) MENU_ACTION=7  ;;
        2) MENU_ACTION=15 ;;
        3) MENU_ACTION=16 ;;
        4) MENU_ACTION=25 ;;
        5) MENU_ACTION=33 ;;
        6) MENU_ACTION=34 ;;
        b|B) MENU_ACTION="" ;;
        *)
            msg_warn "Invalid selection."
            MENU_ACTION=""
            ;;
    esac
}

_submenu_advanced_git() {
    local choice=""
    MENU_ACTION=""

    echo ""
    msg_bold "  Advanced Git"
    echo ""
    echo "    ${_c_green}1${_c_reset}) Reset / undo changes"
    echo "    ${_c_green}2${_c_reset}) Tag management"
    echo "    ${_c_green}3${_c_reset}) Stash management"
    echo "    ${_c_green}4${_c_reset}) Remote management"
    echo "    ${_c_green}5${_c_reset}) Submodule management"
    echo "    ${_c_green}6${_c_reset}) Patch create / apply"
    echo "    ${_c_green}7${_c_reset}) Signed commits (GPG/SSH)"
    echo "    ${_c_green}8${_c_reset}) Archive / bundle"
    echo "    ${_c_green}9${_c_reset}) Clean untracked files"
    echo ""
    echo "    ${_c_dim}b) Back to categories${_c_reset}"
    msg_line

    read -rp "  Choice: " choice

    case "$choice" in
        1) MENU_ACTION=8  ;;
        2) MENU_ACTION=13 ;;
        3) MENU_ACTION=14 ;;
        4) MENU_ACTION=19 ;;
        5) MENU_ACTION=24 ;;
        6) MENU_ACTION=37 ;;
        7) MENU_ACTION=38 ;;
        8) MENU_ACTION=39 ;;
        9) MENU_ACTION=36 ;;
        b|B) MENU_ACTION="" ;;
        *)
            msg_warn "Invalid selection."
            MENU_ACTION=""
            ;;
    esac
}

_submenu_collaboration() {
    local choice=""
    MENU_ACTION=""

    echo ""
    msg_bold "  Collaboration"
    echo ""
    echo "    ${_c_green}1${_c_reset}) Structured commit (conventional)"
    echo "    ${_c_green}2${_c_reset}) Undo last commit (safe)"
    echo "    ${_c_green}3${_c_reset}) Backup branch"
    echo "    ${_c_green}4${_c_reset}) Pull request / issues"
    echo "    ${_c_green}5${_c_reset}) Generate changelog"
    echo "    ${_c_green}6${_c_reset}) Co-author management"
    echo "    ${_c_green}7${_c_reset}) Git flow (feature/release/hotfix)"
    echo ""
    echo "    ${_c_dim}b) Back to categories${_c_reset}"
    msg_line

    read -rp "  Choice: " choice

    case "$choice" in
        1) MENU_ACTION=21 ;;
        2) MENU_ACTION=26 ;;
        3) MENU_ACTION=27 ;;
        4) MENU_ACTION=29 ;;
        5) MENU_ACTION=30 ;;
        6) MENU_ACTION=31 ;;
        7) MENU_ACTION=35 ;;
        b|B) MENU_ACTION="" ;;
        *)
            msg_warn "Invalid selection."
            MENU_ACTION=""
            ;;
    esac
}

_submenu_tools_settings() {
    local choice=""
    MENU_ACTION=""

    echo ""
    msg_bold "  Tools & Settings"
    echo ""
    echo "    ${_c_green}1${_c_reset}) SSH key setup"
    echo "    ${_c_green}2${_c_reset}) Gitignore generator"
    echo "    ${_c_green}3${_c_reset}) Git configuration"
    echo "    ${_c_green}4${_c_reset}) Git hooks management"
    echo "    ${_c_green}5${_c_reset}) Repository statistics"
    echo "    ${_c_green}6${_c_reset}) Secret scanner"
    echo "    ${_c_green}7${_c_reset}) Repo health check"
    echo "    ${_c_green}8${_c_reset}) Export / import config"
    echo "    ${_c_green}9${_c_reset}) Check for updates"
    echo ""
    echo "    ${_c_dim}b) Back to categories${_c_reset}"
    msg_line

    read -rp "  Choice: " choice

    case "$choice" in
        1) MENU_ACTION=11 ;;
        2) MENU_ACTION=17 ;;
        3) MENU_ACTION=20 ;;
        4) MENU_ACTION=28 ;;
        5) MENU_ACTION=32 ;;
        6) MENU_ACTION=40 ;;
        7) MENU_ACTION=41 ;;
        8) MENU_ACTION=42 ;;
        9) MENU_ACTION=43 ;;
        b|B) MENU_ACTION="" ;;
        *)
            msg_warn "Invalid selection."
            MENU_ACTION=""
            ;;
    esac
}

##############################################################################
# track_command_usage — Record each command invocation for favorites
#   $1 : action number (1-34)
#   File format (~/.git-connect-usage): "count action_number" per line
##############################################################################
track_command_usage() {
    local action="$1"
    local usage_file="$HOME/.git-connect-usage"
    local temp_file
    local found=0
    local line count num

    temp_file="$(mktemp)"

    if [[ -f "$usage_file" ]]; then
        while IFS=' ' read -r count num; do
            # Skip blank or malformed lines
            [[ -z "$count" || -z "$num" ]] && continue
            if [[ "$num" == "$action" ]]; then
                echo "$(( count + 1 )) $num" >> "$temp_file"
                found=1
            else
                echo "$count $num" >> "$temp_file"
            fi
        done < "$usage_file"
    fi

    if [[ "$found" -eq 0 ]]; then
        echo "1 $action" >> "$temp_file"
    fi

    mv -f "$temp_file" "$usage_file"
}

##############################################################################
# show_recent_commands — Display top 5 most-used commands as quick actions
#   Sets MENU_ACTION to selected action number, or "" if user wants full menu.
##############################################################################
show_recent_commands() {
    local usage_file="$HOME/.git-connect-usage"
    local choice=""
    local -a top_actions=()
    local -a top_counts=()
    local count num desc i

    MENU_ACTION=""

    # Nothing to show if no usage data yet
    [[ -f "$usage_file" ]] || return 0

    # Read the top 5 entries sorted by count descending
    while IFS=' ' read -r count num; do
        [[ -z "$count" || -z "$num" ]] && continue
        top_actions+=("$num")
        top_counts+=("$count")
    done < <(sort -rn -k1,1 "$usage_file" | head -n 5)

    # Need at least one entry to display anything
    [[ ${#top_actions[@]} -eq 0 ]] && return 0

    echo ""
    msg_dim "  Quick actions (most used):"
    echo ""

    for i in "${!top_actions[@]}"; do
        desc="$(_action_description "${top_actions[$i]}")"
        echo "    ${_c_cyan}$(( i + 1 ))${_c_reset}) ${desc} ${_c_dim}(used ${top_counts[$i]}x)${_c_reset}"
    done

    echo ""
    echo "    ${_c_dim}Enter) Skip to full menu${_c_reset}"
    msg_line

    read -rp "  Quick action [1-${#top_actions[@]}]: " choice

    # Empty input — user wants the full menu
    if [[ -z "$choice" ]]; then
        MENU_ACTION=""
        return 0
    fi

    # Validate numeric range
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#top_actions[@]} )); then
        MENU_ACTION="${top_actions[$(( choice - 1 ))]}"
        return 0
    fi

    # Invalid input — fall through to full menu
    MENU_ACTION=""
    return 0
}

##############################################################################
# _action_description — Map an action number to a short human-readable label
#   $1 : action number
#   Prints the description to stdout.
##############################################################################
_action_description() {
    local action="$1"
    case "$action" in
        1)  echo "Push" ;;
        2)  echo "Force push" ;;
        3)  echo "Branch+push" ;;
        4)  echo "Check diff" ;;
        5)  echo "Pull" ;;
        6)  echo "Merge" ;;
        7)  echo "Full diff" ;;
        8)  echo "Reset" ;;
        9)  echo "Clone" ;;
        10) echo "Sync" ;;
        11) echo "SSH" ;;
        12) echo "Branches" ;;
        13) echo "Tags" ;;
        14) echo "Stash" ;;
        15) echo "History" ;;
        16) echo "Amend" ;;
        17) echo "Gitignore" ;;
        18) echo "Cherry-pick" ;;
        19) echo "Remotes" ;;
        20) echo "Config" ;;
        21) echo "Structured commit" ;;
        22) echo "Rebase" ;;
        23) echo "Worktree" ;;
        24) echo "Submodule" ;;
        25) echo "Bisect" ;;
        26) echo "Undo" ;;
        27) echo "Backup" ;;
        28) echo "Hooks" ;;
        29) echo "PR/Issues" ;;
        30) echo "Changelog" ;;
        31) echo "Co-authors" ;;
        32) echo "Stats" ;;
        33) echo "Blame" ;;
        34) echo "Diff viewer" ;;
        35) echo "Git flow" ;;
        36) echo "Clean" ;;
        37) echo "Patch" ;;
        38) echo "Signing" ;;
        39) echo "Archive" ;;
        40) echo "Scanner" ;;
        41) echo "Health" ;;
        42) echo "Config export" ;;
        43) echo "Update" ;;
        *)  echo "Action $action" ;;
    esac
}

# ================================
# v5.0 — Git Features
# ================================
##############################################################################
# git_flow_helper — Git flow branch management
##############################################################################
git_flow_helper() {
    msg_header "Git Flow Helper"

    while true; do
        echo ""
        msg_bold "Git Flow Operations:"
        echo "  1) Start feature"
        echo "  2) Finish feature"
        echo "  3) Start release"
        echo "  4) Finish release"
        echo "  5) Start hotfix"
        echo "  6) Finish hotfix"
        echo "  7) Back"
        echo ""

        local choice
        read -rp "Select an option: " choice

        case "$choice" in
            1)
                local name
                read -rp "Feature name: " name
                if [[ -z "$name" ]]; then
                    msg_error "Feature name cannot be empty"
                    continue
                fi
                msg_info "Creating feature branch: feature/$name"
                if run_git checkout -b "feature/$name" "${CONF_DEFAULT_BRANCH:-main}"; then
                    msg_success "Feature branch 'feature/$name' created"
                    log_action "FLOW_FEATURE_START" "feature/$name from ${CONF_DEFAULT_BRANCH:-main}"
                else
                    msg_error "Failed to create feature branch 'feature/$name'"
                fi
                ;;
            2)
                local branches
                branches=$(git branch --list "feature/*" 2>/dev/null | sed 's/^[* ]*//')
                if [[ -z "$branches" ]]; then
                    msg_warn "No feature branches found"
                    continue
                fi

                msg_info "Feature branches:"
                local i=1
                local branch_array=()
                while IFS= read -r branch; do
                    echo "  $i) $branch"
                    branch_array+=("$branch")
                    ((i++))
                done <<< "$branches"
                echo ""

                local selection
                read -rp "Select branch to finish (number): " selection
                if [[ -z "$selection" ]] || ! [[ "$selection" =~ ^[0-9]+$ ]] || (( selection < 1 || selection > ${#branch_array[@]} )); then
                    msg_error "Invalid selection"
                    continue
                fi

                local selected="${branch_array[$((selection - 1))]}"
                local feat_name="${selected#feature/}"
                msg_info "Finishing feature: $selected"

                if run_git checkout "${CONF_DEFAULT_BRANCH:-main}" && run_git merge --no-ff "feature/$feat_name"; then
                    msg_success "Feature '$feat_name' merged into ${CONF_DEFAULT_BRANCH:-main}"
                    log_action "FLOW_FEATURE_FINISH" "feature/$feat_name merged into ${CONF_DEFAULT_BRANCH:-main}"

                    local delete_branch
                    read -rp "Delete branch 'feature/$feat_name'? [y/N]: " delete_branch
                    if [[ "$delete_branch" =~ ^[Yy]$ ]]; then
                        if run_git branch -d "feature/$feat_name"; then
                            msg_success "Branch 'feature/$feat_name' deleted"
                            log_action "FLOW_BRANCH_DELETE" "feature/$feat_name"
                        else
                            msg_error "Failed to delete branch 'feature/$feat_name'"
                        fi
                    fi
                else
                    msg_error "Failed to finish feature '$feat_name'"
                fi
                ;;
            3)
                local version
                read -rp "Release version: " version
                if [[ -z "$version" ]]; then
                    msg_error "Release version cannot be empty"
                    continue
                fi
                msg_info "Creating release branch: release/$version"
                if run_git checkout -b "release/$version" "${CONF_DEFAULT_BRANCH:-main}"; then
                    msg_success "Release branch 'release/$version' created"
                    log_action "FLOW_RELEASE_START" "release/$version from ${CONF_DEFAULT_BRANCH:-main}"
                else
                    msg_error "Failed to create release branch 'release/$version'"
                fi
                ;;
            4)
                local branches
                branches=$(git branch --list "release/*" 2>/dev/null | sed 's/^[* ]*//')
                if [[ -z "$branches" ]]; then
                    msg_warn "No release branches found"
                    continue
                fi

                msg_info "Release branches:"
                local i=1
                local branch_array=()
                while IFS= read -r branch; do
                    echo "  $i) $branch"
                    branch_array+=("$branch")
                    ((i++))
                done <<< "$branches"
                echo ""

                local selection
                read -rp "Select release to finish (number): " selection
                if [[ -z "$selection" ]] || ! [[ "$selection" =~ ^[0-9]+$ ]] || (( selection < 1 || selection > ${#branch_array[@]} )); then
                    msg_error "Invalid selection"
                    continue
                fi

                local selected="${branch_array[$((selection - 1))]}"
                local rel_version="${selected#release/}"
                msg_info "Finishing release: $rel_version"

                if run_git checkout "${CONF_DEFAULT_BRANCH:-main}" && run_git merge --no-ff "release/$rel_version" && run_git tag -a "$rel_version" -m "Release $rel_version"; then
                    msg_success "Release '$rel_version' merged and tagged"
                    log_action "FLOW_RELEASE_FINISH" "release/$rel_version merged, tagged $rel_version"

                    local delete_branch
                    read -rp "Delete branch 'release/$rel_version'? [y/N]: " delete_branch
                    if [[ "$delete_branch" =~ ^[Yy]$ ]]; then
                        if run_git branch -d "release/$rel_version"; then
                            msg_success "Branch 'release/$rel_version' deleted"
                            log_action "FLOW_BRANCH_DELETE" "release/$rel_version"
                        else
                            msg_error "Failed to delete branch 'release/$rel_version'"
                        fi
                    fi
                else
                    msg_error "Failed to finish release '$rel_version'"
                fi
                ;;
            5)
                local name
                read -rp "Hotfix name: " name
                if [[ -z "$name" ]]; then
                    msg_error "Hotfix name cannot be empty"
                    continue
                fi
                msg_info "Creating hotfix branch: hotfix/$name"
                if run_git checkout -b "hotfix/$name" "${CONF_DEFAULT_BRANCH:-main}"; then
                    msg_success "Hotfix branch 'hotfix/$name' created"
                    log_action "FLOW_HOTFIX_START" "hotfix/$name from ${CONF_DEFAULT_BRANCH:-main}"
                else
                    msg_error "Failed to create hotfix branch 'hotfix/$name'"
                fi
                ;;
            6)
                local branches
                branches=$(git branch --list "hotfix/*" 2>/dev/null | sed 's/^[* ]*//')
                if [[ -z "$branches" ]]; then
                    msg_warn "No hotfix branches found"
                    continue
                fi

                msg_info "Hotfix branches:"
                local i=1
                local branch_array=()
                while IFS= read -r branch; do
                    echo "  $i) $branch"
                    branch_array+=("$branch")
                    ((i++))
                done <<< "$branches"
                echo ""

                local selection
                read -rp "Select hotfix to finish (number): " selection
                if [[ -z "$selection" ]] || ! [[ "$selection" =~ ^[0-9]+$ ]] || (( selection < 1 || selection > ${#branch_array[@]} )); then
                    msg_error "Invalid selection"
                    continue
                fi

                local selected="${branch_array[$((selection - 1))]}"
                local fix_name="${selected#hotfix/}"
                msg_info "Finishing hotfix: $fix_name"

                if run_git checkout "${CONF_DEFAULT_BRANCH:-main}" && run_git merge --no-ff "hotfix/$fix_name"; then
                    msg_success "Hotfix '$fix_name' merged into ${CONF_DEFAULT_BRANCH:-main}"
                    log_action "FLOW_HOTFIX_FINISH" "hotfix/$fix_name merged into ${CONF_DEFAULT_BRANCH:-main}"

                    local delete_branch
                    read -rp "Delete branch 'hotfix/$fix_name'? [y/N]: " delete_branch
                    if [[ "$delete_branch" =~ ^[Yy]$ ]]; then
                        if run_git branch -d "hotfix/$fix_name"; then
                            msg_success "Branch 'hotfix/$fix_name' deleted"
                            log_action "FLOW_BRANCH_DELETE" "hotfix/$fix_name"
                        else
                            msg_error "Failed to delete branch 'hotfix/$fix_name'"
                        fi
                    fi
                else
                    msg_error "Failed to finish hotfix '$fix_name'"
                fi
                ;;
            7)
                return 0
                ;;
            *)
                msg_error "Invalid option"
                ;;
        esac
    done
}

##############################################################################
# clean_helper — Remove untracked files with preview
##############################################################################
clean_helper() {
    msg_header "Clean Helper"

    while true; do
        echo ""
        msg_bold "Clean Operations:"
        echo "  1) Preview untracked files"
        echo "  2) Remove untracked files only"
        echo "  3) Remove untracked files + directories"
        echo "  4) Remove ignored files"
        echo "  5) Remove everything (untracked + ignored)"
        echo "  6) Back"
        echo ""

        local choice
        read -rp "Select an option: " choice

        case "$choice" in
            1)
                msg_info "Previewing untracked files and directories:"
                msg_line
                git clean -dn 2>/dev/null
                msg_line
                log_action "CLEAN_PREVIEW" "previewed untracked files"
                ;;
            2)
                msg_info "Files that would be removed:"
                msg_line
                local preview
                preview=$(git clean -n 2>/dev/null)
                if [[ -z "$preview" ]]; then
                    msg_warn "No untracked files to remove"
                    continue
                fi
                echo "$preview"
                msg_line

                local confirm
                read -rp "Remove these files? [y/N]: " confirm
                if [[ "$confirm" =~ ^[Yy]$ ]]; then
                    if run_git clean -f; then
                        msg_success "Untracked files removed"
                        log_action "CLEAN_FILES" "removed untracked files"
                    else
                        msg_error "Failed to remove untracked files"
                    fi
                else
                    msg_info "Cancelled"
                fi
                ;;
            3)
                msg_info "Files and directories that would be removed:"
                msg_line
                local preview
                preview=$(git clean -dn 2>/dev/null)
                if [[ -z "$preview" ]]; then
                    msg_warn "No untracked files or directories to remove"
                    continue
                fi
                echo "$preview"
                msg_line

                local confirm
                read -rp "Remove these files and directories? [y/N]: " confirm
                if [[ "$confirm" =~ ^[Yy]$ ]]; then
                    if run_git clean -fd; then
                        msg_success "Untracked files and directories removed"
                        log_action "CLEAN_FILES_DIRS" "removed untracked files and directories"
                    else
                        msg_error "Failed to remove untracked files and directories"
                    fi
                else
                    msg_info "Cancelled"
                fi
                ;;
            4)
                msg_info "Ignored files that would be removed:"
                msg_line
                local preview
                preview=$(git clean -nX 2>/dev/null)
                if [[ -z "$preview" ]]; then
                    msg_warn "No ignored files to remove"
                    continue
                fi
                echo "$preview"
                msg_line

                local confirm
                read -rp "Remove these ignored files? [y/N]: " confirm
                if [[ "$confirm" =~ ^[Yy]$ ]]; then
                    if run_git clean -fX; then
                        msg_success "Ignored files removed"
                        log_action "CLEAN_IGNORED" "removed ignored files"
                    else
                        msg_error "Failed to remove ignored files"
                    fi
                else
                    msg_info "Cancelled"
                fi
                ;;
            5)
                msg_warn "This will remove ALL untracked and ignored files!"
                msg_info "Files and directories that would be removed:"
                msg_line
                local preview
                preview=$(git clean -ndx 2>/dev/null)
                if [[ -z "$preview" ]]; then
                    msg_warn "No files to remove"
                    continue
                fi
                echo "$preview"
                msg_line

                local confirm
                read -rp "Are you sure you want to remove EVERYTHING listed above? [y/N]: " confirm
                if [[ "$confirm" =~ ^[Yy]$ ]]; then
                    local confirm2
                    read -rp "This is DESTRUCTIVE and cannot be undone. Type 'yes' to confirm: " confirm2
                    if [[ "$confirm2" == "yes" ]]; then
                        if run_git clean -fdx; then
                            msg_success "All untracked and ignored files removed"
                            log_action "CLEAN_ALL" "removed all untracked and ignored files"
                        else
                            msg_error "Failed to remove files"
                        fi
                    else
                        msg_info "Cancelled"
                    fi
                else
                    msg_info "Cancelled"
                fi
                ;;
            6)
                return 0
                ;;
            *)
                msg_error "Invalid option"
                ;;
        esac
    done
}

##############################################################################
# patch_management — Create and apply patches
##############################################################################
patch_management() {
    msg_header "Patch Management"

    while true; do
        echo ""
        msg_bold "Patch Operations:"
        echo "  1) Create patch from last N commits"
        echo "  2) Create patch from specific commit"
        echo "  3) Create patch between two refs"
        echo "  4) Apply patch file"
        echo "  5) Check if patch applies cleanly"
        echo "  6) Back"
        echo ""

        local choice
        read -rp "Select an option: " choice

        case "$choice" in
            1)
                local count
                read -rp "Number of commits to include: " count
                if [[ -z "$count" ]] || ! [[ "$count" =~ ^[0-9]+$ ]] || (( count < 1 )); then
                    msg_error "Please enter a valid positive number"
                    continue
                fi
                msg_info "Creating patch from last $count commit(s)..."
                if run_git format-patch "-$count" HEAD; then
                    msg_success "Patch file(s) created"
                    log_action "PATCH_CREATE" "from last $count commit(s)"
                else
                    msg_error "Failed to create patch"
                fi
                ;;
            2)
                local hash
                read -rp "Commit hash: " hash
                if [[ -z "$hash" ]]; then
                    msg_error "Commit hash cannot be empty"
                    continue
                fi
                msg_info "Creating patch from commit $hash..."
                if run_git format-patch -1 "$hash"; then
                    msg_success "Patch file created"
                    log_action "PATCH_CREATE" "from commit $hash"
                else
                    msg_error "Failed to create patch from commit $hash"
                fi
                ;;
            3)
                local start_ref end_ref
                read -rp "Start ref (older): " start_ref
                if [[ -z "$start_ref" ]]; then
                    msg_error "Start ref cannot be empty"
                    continue
                fi
                read -rp "End ref (newer): " end_ref
                if [[ -z "$end_ref" ]]; then
                    msg_error "End ref cannot be empty"
                    continue
                fi
                msg_info "Creating patch for $start_ref..$end_ref..."
                if run_git format-patch "$start_ref..$end_ref"; then
                    msg_success "Patch file(s) created"
                    log_action "PATCH_CREATE" "range $start_ref..$end_ref"
                else
                    msg_error "Failed to create patch for range $start_ref..$end_ref"
                fi
                ;;
            4)
                local file
                read -rp "Path to .patch file: " file
                if [[ -z "$file" ]]; then
                    msg_error "File path cannot be empty"
                    continue
                fi
                if [[ ! -f "$file" ]]; then
                    msg_error "File not found: $file"
                    continue
                fi
                msg_info "Applying patch: $file"
                if run_git am "$file"; then
                    msg_success "Patch applied successfully"
                    log_action "PATCH_APPLY" "$file"
                else
                    msg_error "Failed to apply patch. Run 'git am --abort' to revert"
                fi
                ;;
            5)
                local file
                read -rp "Path to .patch file: " file
                if [[ -z "$file" ]]; then
                    msg_error "File path cannot be empty"
                    continue
                fi
                if [[ ! -f "$file" ]]; then
                    msg_error "File not found: $file"
                    continue
                fi
                msg_info "Checking patch: $file"
                if git apply --check "$file" 2>&1; then
                    msg_success "Patch applies cleanly"
                else
                    msg_warn "Patch does NOT apply cleanly"
                fi
                log_action "PATCH_CHECK" "$file"
                ;;
            6)
                return 0
                ;;
            *)
                msg_error "Invalid option"
                ;;
        esac
    done
}

##############################################################################
# signed_commits_setup — GPG/SSH commit signing configuration
##############################################################################
signed_commits_setup() {
    msg_header "Signed Commits Setup"

    while true; do
        echo ""
        msg_bold "Signing Operations:"
        echo "  1) Check current signing config"
        echo "  2) Setup GPG signing"
        echo "  3) Setup SSH signing"
        echo "  4) Toggle sign commits"
        echo "  5) Sign a specific commit"
        echo "  6) Back"
        echo ""

        local choice
        read -rp "Select an option: " choice

        case "$choice" in
            1)
                msg_info "Current signing configuration:"
                msg_line
                local signing_key gpg_format commit_gpgsign
                signing_key=$(git config --get user.signingkey 2>/dev/null || echo "(not set)")
                gpg_format=$(git config --get gpg.format 2>/dev/null || echo "(not set)")
                commit_gpgsign=$(git config --get commit.gpgsign 2>/dev/null || echo "(not set)")
                echo "  ${_c_bold}user.signingkey${_c_reset}:  $signing_key"
                echo "  ${_c_bold}gpg.format${_c_reset}:      $gpg_format"
                echo "  ${_c_bold}commit.gpgsign${_c_reset}:  $commit_gpgsign"
                msg_line
                log_action "SIGN_CHECK" "checked signing config"
                ;;
            2)
                msg_info "Available GPG secret keys:"
                msg_line
                local gpg_output
                gpg_output=$(gpg --list-secret-keys --keyid-format=long 2>/dev/null)
                if [[ -z "$gpg_output" ]]; then
                    msg_warn "No GPG secret keys found. Generate one with: gpg --full-generate-key"
                    continue
                fi
                echo "$gpg_output"
                msg_line

                local key
                read -rp "Enter the GPG key ID to use: " key
                if [[ -z "$key" ]]; then
                    msg_error "Key ID cannot be empty"
                    continue
                fi
                msg_info "Configuring GPG signing with key: $key"
                if git config --local user.signingkey "$key" && git config --local commit.gpgsign true; then
                    msg_success "GPG signing configured"
                    log_action "SIGN_GPG_SETUP" "configured key $key"
                else
                    msg_error "Failed to configure GPG signing"
                fi
                ;;
            3)
                local key_path
                read -rp "Path to SSH public key [~/.ssh/id_ed25519.pub]: " key_path
                key_path="${key_path:-$HOME/.ssh/id_ed25519.pub}"
                if [[ ! -f "$key_path" ]]; then
                    msg_error "SSH key not found: $key_path"
                    continue
                fi
                msg_info "Configuring SSH signing with key: $key_path"
                if git config --local gpg.format ssh && git config --local user.signingkey "$key_path" && git config --local commit.gpgsign true; then
                    msg_success "SSH signing configured"
                    log_action "SIGN_SSH_SETUP" "configured key $key_path"
                else
                    msg_error "Failed to configure SSH signing"
                fi
                ;;
            4)
                local current
                current=$(git config --get commit.gpgsign 2>/dev/null || echo "false")
                if [[ "$current" == "true" ]]; then
                    git config --local commit.gpgsign false
                    msg_success "Commit signing disabled"
                    log_action "SIGN_TOGGLE" "disabled commit signing"
                else
                    git config --local commit.gpgsign true
                    msg_success "Commit signing enabled"
                    log_action "SIGN_TOGGLE" "enabled commit signing"
                fi
                ;;
            5)
                local hash
                read -rp "Commit hash (leave empty for last commit): " hash
                if [[ -z "$hash" ]]; then
                    msg_info "Signing the last commit..."
                    if run_git commit --amend --no-edit -S; then
                        msg_success "Last commit signed"
                        log_action "SIGN_COMMIT" "signed last commit"
                    else
                        msg_error "Failed to sign last commit"
                    fi
                else
                    msg_warn "Signing older commits requires an interactive rebase."
                    msg_info "To sign commit $hash, run:"
                    echo "  git rebase --exec 'git commit --amend --no-edit -S' $hash~1"
                    msg_dim "This will re-sign all commits from $hash to HEAD."
                    log_action "SIGN_COMMIT" "provided instructions for signing $hash"
                fi
                ;;
            6)
                return 0
                ;;
            *)
                msg_error "Invalid option"
                ;;
        esac
    done
}

##############################################################################
# archive_bundle — Create archives and bundles
##############################################################################
archive_bundle() {
    msg_header "Archive & Bundle"

    while true; do
        echo ""
        msg_bold "Archive Operations:"
        echo "  1) Create .tar.gz archive"
        echo "  2) Create .zip archive"
        echo "  3) Create git bundle"
        echo "  4) Verify bundle"
        echo "  5) Clone from bundle"
        echo "  6) Back"
        echo ""

        local choice
        read -rp "Select an option: " choice

        case "$choice" in
            1)
                local ref output_name prefix
                read -rp "Git ref to archive [HEAD]: " ref
                ref="${ref:-HEAD}"
                read -rp "Archive prefix (directory name inside archive): " prefix
                if [[ -z "$prefix" ]]; then
                    msg_error "Prefix cannot be empty"
                    continue
                fi
                read -rp "Output filename (e.g. project.tar.gz): " output_name
                if [[ -z "$output_name" ]]; then
                    msg_error "Output filename cannot be empty"
                    continue
                fi
                msg_info "Creating tar.gz archive from $ref..."
                if run_git archive --format=tar.gz --prefix="$prefix/" -o "$output_name" "$ref"; then
                    msg_success "Archive created: $output_name"
                    log_action "ARCHIVE_TARGZ" "$ref -> $output_name"
                else
                    msg_error "Failed to create archive"
                fi
                ;;
            2)
                local ref output_name prefix
                read -rp "Git ref to archive [HEAD]: " ref
                ref="${ref:-HEAD}"
                read -rp "Archive prefix (directory name inside archive): " prefix
                if [[ -z "$prefix" ]]; then
                    msg_error "Prefix cannot be empty"
                    continue
                fi
                read -rp "Output filename (e.g. project.zip): " output_name
                if [[ -z "$output_name" ]]; then
                    msg_error "Output filename cannot be empty"
                    continue
                fi
                msg_info "Creating zip archive from $ref..."
                if run_git archive --format=zip --prefix="$prefix/" -o "$output_name" "$ref"; then
                    msg_success "Archive created: $output_name"
                    log_action "ARCHIVE_ZIP" "$ref -> $output_name"
                else
                    msg_error "Failed to create archive"
                fi
                ;;
            3)
                local ref_range output_name
                read -rp "Ref range to bundle [--all]: " ref_range
                ref_range="${ref_range:---all}"
                read -rp "Output filename (e.g. repo.bundle): " output_name
                if [[ -z "$output_name" ]]; then
                    msg_error "Output filename cannot be empty"
                    continue
                fi
                msg_info "Creating bundle with refs: $ref_range"
                if run_git bundle create "$output_name" $ref_range; then
                    msg_success "Bundle created: $output_name"
                    log_action "BUNDLE_CREATE" "$ref_range -> $output_name"
                else
                    msg_error "Failed to create bundle"
                fi
                ;;
            4)
                local file
                read -rp "Path to bundle file: " file
                if [[ -z "$file" ]]; then
                    msg_error "File path cannot be empty"
                    continue
                fi
                if [[ ! -f "$file" ]]; then
                    msg_error "File not found: $file"
                    continue
                fi
                msg_info "Verifying bundle: $file"
                if git bundle verify "$file" 2>&1; then
                    msg_success "Bundle is valid"
                else
                    msg_warn "Bundle verification failed"
                fi
                log_action "BUNDLE_VERIFY" "$file"
                ;;
            5)
                local file dir
                read -rp "Path to bundle file: " file
                if [[ -z "$file" ]]; then
                    msg_error "File path cannot be empty"
                    continue
                fi
                if [[ ! -f "$file" ]]; then
                    msg_error "File not found: $file"
                    continue
                fi
                read -rp "Directory to clone into: " dir
                if [[ -z "$dir" ]]; then
                    msg_error "Directory cannot be empty"
                    continue
                fi
                msg_info "Cloning from bundle: $file -> $dir"
                if run_git clone "$file" "$dir"; then
                    msg_success "Cloned from bundle into: $dir"
                    log_action "BUNDLE_CLONE" "$file -> $dir"
                else
                    msg_error "Failed to clone from bundle"
                fi
                ;;
            6)
                return 0
                ;;
            *)
                msg_error "Invalid option"
                ;;
        esac
    done
}

# ================================
# v5.0 — Safety & Polish
# ================================
secret_scanner() {
    msg_header "Secret Scanner"

    local patterns=()
    local pattern_names=()

    patterns+=('AKIA[0-9A-Z]{16}')
    pattern_names+=("AWS Access Key ID")

    patterns+=('(api[_-]?key|apikey|api[_-]?secret)\s*[:=]\s*['"'"'"][^\s'"'"'"]{8,}')
    pattern_names+=("Generic API Key/Secret")

    patterns+=('-----BEGIN (RSA|DSA|EC|OPENSSH) PRIVATE KEY-----')
    pattern_names+=("Private Key")

    patterns+=('(token|secret|password|passwd|pwd)\s*[:=]\s*['"'"'"][^\s'"'"'"]{8,}')
    pattern_names+=("Token/Secret/Password")

    patterns+=('['"'"'"][0-9a-zA-Z/+]{40}['"'"'"]')
    pattern_names+=("AWS Secret Key (high-entropy 40-char)")

    patterns+=('gh[pousr]_[A-Za-z0-9_]{36,}')
    pattern_names+=("GitHub Token")

    local staged_files
    staged_files=$(git diff --cached --name-only --diff-filter=ACM 2>/dev/null)

    if [[ -z "$staged_files" ]]; then
        msg_warn "No staged files to scan."
        msg_info "Stage files with 'git add' first, then run the scanner."
        log_action "SECRET_SCAN" "No staged files found"
        return 0
    fi

    local file_count
    file_count=$(echo "$staged_files" | wc -l)
    msg_info "Scanning ${file_count} staged file(s) for secrets..."
    msg_line

    local total_findings=0
    local findings_report=""

    while IFS= read -r file; do
        [[ -z "$file" ]] && continue
        [[ ! -f "$file" ]] && continue

        local i
        for i in "${!patterns[@]}"; do
            local pattern="${patterns[$i]}"
            local pname="${pattern_names[$i]}"
            local matches

            matches=$(grep -nE "$pattern" "$file" 2>/dev/null)
            if [[ -n "$matches" ]]; then
                while IFS= read -r match_line; do
                    local line_num="${match_line%%:*}"
                    local line_content="${match_line#*:}"
                    # Truncate long lines for display
                    if [[ ${#line_content} -gt 120 ]]; then
                        line_content="${line_content:0:117}..."
                    fi
                    findings_report+="  ${_c_red}FOUND${_c_reset} ${_c_bold}${pname}${_c_reset}\n"
                    findings_report+="    File: ${_c_cyan}${file}${_c_reset} Line: ${_c_yellow}${line_num}${_c_reset}\n"
                    findings_report+="    ${_c_dim}${line_content}${_c_reset}\n\n"
                    total_findings=$((total_findings + 1))
                done <<< "$matches"
            fi
        done
    done <<< "$staged_files"

    msg_line

    if [[ $total_findings -gt 0 ]]; then
        msg_error "Found ${total_findings} potential secret(s) in staged files!"
        echo ""
        echo -e "$findings_report"
        msg_warn "Review each finding carefully before committing."
        log_action "SECRET_SCAN" "Found ${total_findings} potential secret(s) in ${file_count} file(s)"
    else
        msg_success "No secrets detected in staged files."
        log_action "SECRET_SCAN" "Clean scan across ${file_count} file(s)"
    fi

    echo ""
    local install_hook
    read -rp "$(echo -e "${_c_bold}Install as pre-commit hook?${_c_reset} (y/n): ")" install_hook

    if [[ "$install_hook" =~ ^[Yy]$ ]]; then
        local hook_dir
        hook_dir=$(git rev-parse --git-dir 2>/dev/null)/hooks
        if [[ ! -d "$hook_dir" ]]; then
            msg_error "Could not locate .git/hooks directory."
            return 1
        fi

        local hook_file="${hook_dir}/pre-commit"
        local hook_exists=false

        if [[ -f "$hook_file" ]]; then
            if grep -q "git-connect-secret-scanner" "$hook_file" 2>/dev/null; then
                msg_warn "Secret scanner hook is already installed."
                return $( [[ $total_findings -gt 0 ]] && echo 1 || echo 0 )
            fi
            hook_exists=true
        fi

        local hook_content
        hook_content=$(cat <<'HOOKEOF'
#!/usr/bin/env bash
# git-connect-secret-scanner pre-commit hook

PATTERNS=(
    'AKIA[0-9A-Z]{16}'
    '(api[_-]?key|apikey|api[_-]?secret)\s*[:=]\s*['"'"'"][^\s'"'"'"]{8,}'
    '-----BEGIN (RSA|DSA|EC|OPENSSH) PRIVATE KEY-----'
    '(token|secret|password|passwd|pwd)\s*[:=]\s*['"'"'"][^\s'"'"'"]{8,}'
    '['"'"'"][0-9a-zA-Z/+]{40}['"'"'"]'
    'gh[pousr]_[A-Za-z0-9_]{36,}'
)
PATTERN_NAMES=(
    "AWS Access Key ID"
    "Generic API Key/Secret"
    "Private Key"
    "Token/Secret/Password"
    "AWS Secret Key"
    "GitHub Token"
)

STAGED=$(git diff --cached --name-only --diff-filter=ACM 2>/dev/null)
[ -z "$STAGED" ] && exit 0

FOUND=0
while IFS= read -r file; do
    [ -z "$file" ] && continue
    [ ! -f "$file" ] && continue
    for i in "${!PATTERNS[@]}"; do
        if grep -qE "${PATTERNS[$i]}" "$file" 2>/dev/null; then
            if [ $FOUND -eq 0 ]; then
                echo "ERROR: Potential secrets detected in staged files:"
                echo ""
            fi
            echo "  [${PATTERN_NAMES[$i]}] in $file"
            grep -nE "${PATTERNS[$i]}" "$file" 2>/dev/null | while IFS= read -r line; do
                echo "    $line"
            done
            FOUND=$((FOUND + 1))
        fi
    done
done <<< "$STAGED"

if [ $FOUND -gt 0 ]; then
    echo ""
    echo "Commit blocked. Remove secrets or use 'git commit --no-verify' to bypass."
    exit 1
fi
exit 0
HOOKEOF
)

        if [[ "$hook_exists" == true ]]; then
            msg_info "Appending secret scanner to existing pre-commit hook..."
            echo "" >> "$hook_file"
            echo "# --- git-connect-secret-scanner start ---" >> "$hook_file"
            # For an existing hook, append just the scanning logic (not the shebang)
            echo "$hook_content" | tail -n +3 >> "$hook_file"
            echo "# --- git-connect-secret-scanner end ---" >> "$hook_file"
        else
            echo "$hook_content" > "$hook_file"
        fi

        chmod +x "$hook_file"
        msg_success "Pre-commit hook installed at ${hook_file}"
        log_action "SECRET_SCAN" "Installed pre-commit hook at ${hook_file}"
    fi

    if [[ $total_findings -gt 0 ]]; then
        return 1
    fi
    return 0
}

repo_health_check() {
    msg_header "Repository Health Check"

    if ! git rev-parse --is-inside-work-tree &>/dev/null; then
        msg_error "Not inside a git repository."
        return 1
    fi

    local issues=0
    local warnings=0
    local indicator_ok="${_c_green}[ok]${_c_reset}"
    local indicator_warn="${_c_yellow}[!!]${_c_reset}"
    local indicator_fail="${_c_red}[XX]${_c_reset}"

    # --- a) Large files in working tree ---
    msg_bold "Large Files (>1MB in tracked files)"

    local large_files
    large_files=$(git ls-files -z 2>/dev/null | xargs -0 -I{} sh -c '
        if [ -f "{}" ]; then
            size=$(wc -c < "{}" 2>/dev/null)
            if [ "$size" -gt 1048576 ] 2>/dev/null; then
                echo "$size {}"
            fi
        fi
    ' | sort -rn | head -10)

    if [[ -n "$large_files" ]]; then
        echo -e "  ${indicator_warn} Found large tracked files (top 10):"
        while IFS= read -r entry; do
            local size_bytes="${entry%% *}"
            local fname="${entry#* }"
            local size_mb
            size_mb=$(awk "BEGIN {printf \"%.1f\", ${size_bytes}/1048576}")
            echo -e "    ${_c_yellow}${size_mb}MB${_c_reset}  ${fname}"
        done <<< "$large_files"
        warnings=$((warnings + 1))
    else
        echo -e "  ${indicator_ok} No large tracked files found."
    fi
    echo ""

    # --- b) Large blobs in history ---
    msg_bold "Large Blobs in History (>5MB)"

    local large_blobs
    large_blobs=$(git rev-list --objects --all 2>/dev/null \
        | git cat-file --batch-check='%(objecttype) %(objectsize) %(objectname) %(rest)' 2>/dev/null \
        | awk '$1 == "blob" && $2 > 5242880 {print $2, $4}' \
        | sort -rn \
        | head -5)

    if [[ -n "$large_blobs" ]]; then
        echo -e "  ${indicator_warn} Found large blobs in history (top 5):"
        while IFS= read -r entry; do
            local blob_size="${entry%% *}"
            local blob_path="${entry#* }"
            local blob_mb
            blob_mb=$(awk "BEGIN {printf \"%.1f\", ${blob_size}/1048576}")
            echo -e "    ${_c_yellow}${blob_mb}MB${_c_reset}  ${blob_path}"
        done <<< "$large_blobs"
        warnings=$((warnings + 1))
    else
        echo -e "  ${indicator_ok} No large blobs (>5MB) in history."
    fi
    echo ""

    # --- c) Stale branches (no commits in 3 months) ---
    msg_bold "Stale Branches (no commits in 3+ months)"

    local cutoff_date
    cutoff_date=$(date -d "3 months ago" +%Y-%m-%d 2>/dev/null || date -v-3m +%Y-%m-%d 2>/dev/null)
    local stale_branches=""
    local stale_count=0

    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        local branch_date="${line%% *}"
        local branch_name="${line#* }"
        if [[ "$branch_date" < "$cutoff_date" ]]; then
            stale_branches+="    ${_c_dim}${branch_date}${_c_reset}  ${_c_yellow}${branch_name}${_c_reset}\n"
            stale_count=$((stale_count + 1))
        fi
    done < <(git for-each-ref --sort=committerdate refs/heads/ \
        --format='%(committerdate:short) %(refname:short)' 2>/dev/null)

    if [[ $stale_count -gt 0 ]]; then
        echo -e "  ${indicator_warn} Found ${stale_count} stale branch(es):"
        echo -e "$stale_branches"
        warnings=$((warnings + 1))
    else
        echo -e "  ${indicator_ok} No stale branches."
    fi
    echo ""

    # --- d) Missing upstream ---
    msg_bold "Branches Missing Upstream Tracking"

    local missing_upstream=""
    local missing_count=0

    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        local branch_name="${line%% *}"
        local upstream="${line#* }"
        # If upstream is same as branch_name, it means upstream was empty
        if [[ "$upstream" == "$branch_name" ]] || [[ -z "$upstream" ]]; then
            missing_upstream+="    ${_c_yellow}${branch_name}${_c_reset}\n"
            missing_count=$((missing_count + 1))
        fi
    done < <(git for-each-ref --format='%(refname:short) %(upstream:short)' refs/heads/ 2>/dev/null)

    if [[ $missing_count -gt 0 ]]; then
        echo -e "  ${indicator_warn} ${missing_count} branch(es) without upstream tracking:"
        echo -e "$missing_upstream"
        warnings=$((warnings + 1))
    else
        echo -e "  ${indicator_ok} All branches have upstream tracking."
    fi
    echo ""

    # --- e) Uncommitted changes ---
    msg_bold "Uncommitted Changes"

    local dirty_count
    dirty_count=$(git status --porcelain 2>/dev/null | wc -l)
    dirty_count=$((dirty_count + 0))  # trim whitespace

    if [[ $dirty_count -gt 0 ]]; then
        echo -e "  ${indicator_warn} ${dirty_count} uncommitted change(s) in working tree."
        warnings=$((warnings + 1))
    else
        echo -e "  ${indicator_ok} Working tree is clean."
    fi
    echo ""

    # --- f) Broken refs ---
    msg_bold "Repository Integrity (git fsck)"

    local broken_count
    broken_count=$(git fsck --no-dangling 2>&1 | grep -c "broken" 2>/dev/null || echo "0")
    broken_count=$((broken_count + 0))

    if [[ $broken_count -gt 0 ]]; then
        echo -e "  ${indicator_fail} Found ${broken_count} broken reference(s)!"
        echo -e "    ${_c_dim}Run 'git fsck' for details.${_c_reset}"
        issues=$((issues + 1))
    else
        echo -e "  ${indicator_ok} No broken references."
    fi
    echo ""

    # --- g) Git gc suggestion ---
    msg_bold "Repository Maintenance"

    local git_dir
    git_dir=$(git rev-parse --git-dir 2>/dev/null)
    local git_size_kb=0

    if [[ -d "$git_dir" ]]; then
        git_size_kb=$(du -sk "$git_dir" 2>/dev/null | awk '{print $1}')
        git_size_kb=$((git_size_kb + 0))
    fi

    local git_size_mb
    git_size_mb=$(awk "BEGIN {printf \"%.1f\", ${git_size_kb}/1024}")

    local gc_log="${git_dir}/gc.log"
    local suggest_gc=false

    # Suggest gc if .git > 500MB
    if [[ $git_size_kb -gt 512000 ]]; then
        suggest_gc=true
    fi

    # Suggest gc if gc.log exists (indicates a previous gc issue)
    if [[ -f "$gc_log" ]]; then
        suggest_gc=true
    fi

    # Suggest gc if there are many loose objects
    local loose_count=0
    if [[ -d "${git_dir}/objects" ]]; then
        loose_count=$(find "${git_dir}/objects" -maxdepth 2 -type f 2>/dev/null | wc -l)
        loose_count=$((loose_count + 0))
        if [[ $loose_count -gt 5000 ]]; then
            suggest_gc=true
        fi
    fi

    echo -e "  ${_c_dim}.git directory size: ${git_size_mb}MB${_c_reset}"
    echo -e "  ${_c_dim}Loose objects: ${loose_count}${_c_reset}"

    if [[ "$suggest_gc" == true ]]; then
        echo -e "  ${indicator_warn} Consider running 'git gc --aggressive' to optimize the repository."
        warnings=$((warnings + 1))
    else
        echo -e "  ${indicator_ok} Repository maintenance looks good."
    fi
    echo ""

    # --- Summary ---
    msg_line
    msg_bold "Summary"

    if [[ $issues -eq 0 ]] && [[ $warnings -eq 0 ]]; then
        msg_success "Repository is healthy. No issues or warnings found."
    else
        if [[ $issues -gt 0 ]]; then
            msg_error "${issues} issue(s) found."
        fi
        if [[ $warnings -gt 0 ]]; then
            msg_warn "${warnings} warning(s) found."
        fi
    fi

    log_action "HEALTH_CHECK" "Completed: ${issues} issue(s), ${warnings} warning(s)"
    return 0
}

show_mini_graph() {
    local graph_output
    graph_output=$(git log --oneline --graph --decorate -5 2>/dev/null)

    if [[ -z "$graph_output" ]]; then
        return 0
    fi

    echo ""
    while IFS= read -r line; do
        # Separate the graph characters from the commit info
        # Graph characters are: * | / \ _ and spaces at the start
        local graph_part=""
        local rest="$line"

        # Extract leading graph decoration (everything up to the short hash)
        if [[ "$line" =~ ^([^a-f0-9]*)(([a-f0-9]{7,})(.*))?$ ]]; then
            graph_part="${BASH_REMATCH[1]}"
            local hash="${BASH_REMATCH[3]}"
            local remainder="${BASH_REMATCH[4]}"

            if [[ -n "$hash" ]]; then
                # Colorize: dim graph, yellow hash, rest normal
                echo -e "    ${_c_dim}${graph_part}${_c_reset}${_c_yellow}${hash}${_c_reset}${_c_dim}${remainder}${_c_reset}"
            else
                # Graph-only line (merge lines, etc.)
                echo -e "    ${_c_dim}${line}${_c_reset}"
            fi
        else
            echo -e "    ${_c_dim}${line}${_c_reset}"
        fi
    done <<< "$graph_output"
    echo ""
}

config_export_import() {
    msg_header "Configuration Export/Import"

    local config_file="${CONFIG_FILE:-$HOME/.git-connect.conf}"
    local collab_file="$HOME/.git-connect-collaborators"
    local usage_file="$HOME/.git-connect-usage"

    echo -e "  ${_c_bold}1)${_c_reset} Export configuration"
    echo -e "  ${_c_bold}2)${_c_reset} Import configuration"
    echo -e "  ${_c_bold}3)${_c_reset} Back"
    echo ""

    local choice
    read -rp "$(echo -e "${_c_bold}Select option: ${_c_reset}")" choice

    case "$choice" in
        1)
            # --- Export ---
            msg_bold "Export Configuration"

            local default_path="git-connect-config-backup.tar.gz"
            local output_path
            read -rp "$(echo -e "${_c_bold}Output path${_c_reset} [${default_path}]: ")" output_path
            output_path="${output_path:-$default_path}"

            local files_to_archive=()

            if [[ -f "$config_file" ]]; then
                files_to_archive+=("$config_file")
                msg_info "Including: ${config_file}"
            else
                msg_warn "Config file not found: ${config_file}"
            fi

            if [[ -f "$collab_file" ]]; then
                files_to_archive+=("$collab_file")
                msg_info "Including: ${collab_file}"
            else
                msg_warn "Collaborators file not found: ${collab_file}"
            fi

            if [[ -f "$usage_file" ]]; then
                files_to_archive+=("$usage_file")
                msg_info "Including: ${usage_file}"
            else
                msg_warn "Usage file not found: ${usage_file}"
            fi

            if [[ ${#files_to_archive[@]} -eq 0 ]]; then
                msg_error "No configuration files found to export."
                log_action "CONFIG_EXPORT" "Failed: no configuration files found"
                return 1
            fi

            echo ""
            msg_info "Creating archive: ${output_path}"

            if tar czf "$output_path" "${files_to_archive[@]}" 2>/dev/null; then
                msg_success "Configuration exported to ${output_path}"
                msg_dim "Files archived: ${#files_to_archive[@]}"
                log_action "CONFIG_EXPORT" "Exported ${#files_to_archive[@]} file(s) to ${output_path}"
            else
                msg_error "Failed to create archive."
                log_action "CONFIG_EXPORT" "Failed to create archive at ${output_path}"
                return 1
            fi
            ;;

        2)
            # --- Import ---
            msg_bold "Import Configuration"

            local archive_path
            read -rp "$(echo -e "${_c_bold}Archive path: ${_c_reset}")" archive_path

            if [[ -z "$archive_path" ]]; then
                msg_error "No archive path provided."
                return 1
            fi

            if [[ ! -f "$archive_path" ]]; then
                msg_error "File not found: ${archive_path}"
                return 1
            fi

            # Show contents of the archive
            msg_info "Archive contents:"
            local archive_contents
            archive_contents=$(tar tzf "$archive_path" 2>/dev/null)

            if [[ $? -ne 0 ]]; then
                msg_error "Failed to read archive. Is it a valid .tar.gz file?"
                return 1
            fi

            local overwrite_list=""
            while IFS= read -r archived_file; do
                [[ -z "$archived_file" ]] && continue
                if [[ -f "/$archived_file" ]] || [[ -f "$archived_file" ]]; then
                    echo -e "  ${_c_yellow}OVERWRITE${_c_reset}  ${archived_file}"
                    overwrite_list+="$archived_file "
                else
                    echo -e "  ${_c_green}NEW${_c_reset}       ${archived_file}"
                fi
            done <<< "$archive_contents"

            echo ""

            if [[ -n "$overwrite_list" ]]; then
                msg_warn "Some existing files will be overwritten."
            fi

            local confirm
            read -rp "$(echo -e "${_c_bold}Proceed with import?${_c_reset} (y/n): ")" confirm

            if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
                msg_info "Import cancelled."
                log_action "CONFIG_IMPORT" "Cancelled by user"
                return 0
            fi

            if tar xzf "$archive_path" -C / 2>/dev/null; then
                msg_success "Configuration imported successfully."
                log_action "CONFIG_IMPORT" "Imported from ${archive_path}"
            else
                msg_error "Failed to extract archive."
                log_action "CONFIG_IMPORT" "Failed to extract ${archive_path}"
                return 1
            fi
            ;;

        3)
            return 0
            ;;

        *)
            msg_warn "Invalid option."
            return 1
            ;;
    esac

    return 0
}

# ================================
# Self-update mechanism
# ================================
self_update() {
    msg_header "Self-Update"

    local script_path="${BASH_SOURCE[0]}"
    local config_file="${CONFIG_FILE:-$HOME/.git-connect.conf}"
    local update_url="${CONF_UPDATE_URL:-}"

    msg_info "Current version: ${_c_bold}v${VERSION}${_c_reset}"
    echo ""

    # Check if update URL is configured
    if [[ -z "$update_url" ]]; then
        msg_warn "No update URL configured."
        echo ""
        msg_bold "To enable self-update, add the raw script URL to your config:"
        echo "  ${_c_dim}echo 'update_url=https://raw.githubusercontent.com/USER/REPO/main/.git-ssh-connect.sh' >> $config_file${_c_reset}"
        echo ""

        local set_now
        read -rp "Enter update URL now (or press Enter to skip): " set_now
        if [[ -z "$set_now" ]]; then
            msg_info "Skipped. Configure 'update_url' in $config_file later."
            return 0
        fi
        update_url="$set_now"

        # Save to config
        if [[ -f "$config_file" ]]; then
            echo "update_url=$update_url" >> "$config_file"
        else
            echo "update_url=$update_url" > "$config_file"
        fi
        msg_success "Update URL saved to config."
    fi

    msg_info "Checking for updates..."
    echo "  ${_c_dim}URL: $update_url${_c_reset}"

    # Check that curl or wget is available
    local fetch_cmd=""
    if command -v curl &>/dev/null; then
        fetch_cmd="curl"
    elif command -v wget &>/dev/null; then
        fetch_cmd="wget"
    else
        msg_error "Neither curl nor wget found. Cannot check for updates."
        return 1
    fi

    # Fetch remote script to temp file
    local tmp_file
    tmp_file="$(mktemp)"
    local fetch_ok=false

    if [[ "$fetch_cmd" == "curl" ]]; then
        if curl -fsSL --connect-timeout 10 --max-time 30 "$update_url" -o "$tmp_file" 2>/dev/null; then
            fetch_ok=true
        fi
    else
        if wget -q --timeout=10 -O "$tmp_file" "$update_url" 2>/dev/null; then
            fetch_ok=true
        fi
    fi

    if [[ "$fetch_ok" != true ]]; then
        rm -f "$tmp_file"
        msg_error "Failed to fetch remote script. Check the URL and your connection."
        log_action "SELF_UPDATE" "fetch failed from $update_url"
        return 1
    fi

    # Validate fetched file is a bash script
    local first_line
    first_line=$(head -1 "$tmp_file")
    if [[ "$first_line" != "#!/bin/bash"* ]]; then
        rm -f "$tmp_file"
        msg_error "Downloaded file does not appear to be a valid bash script."
        log_action "SELF_UPDATE" "invalid file from $update_url"
        return 1
    fi

    # Check syntax of downloaded script
    if ! bash -n "$tmp_file" 2>/dev/null; then
        rm -f "$tmp_file"
        msg_error "Downloaded script has syntax errors. Update aborted."
        log_action "SELF_UPDATE" "syntax error in downloaded script"
        return 1
    fi

    # Extract remote version
    local remote_version
    remote_version=$(grep -m1 '^VERSION=' "$tmp_file" 2>/dev/null | sed 's/VERSION="//;s/"//')

    if [[ -z "$remote_version" ]]; then
        rm -f "$tmp_file"
        msg_error "Could not detect version in remote script."
        log_action "SELF_UPDATE" "no version found in remote script"
        return 1
    fi

    echo ""
    echo "  ${_c_cyan}Local version:${_c_reset}   ${_c_bold}v${VERSION}${_c_reset}"
    echo "  ${_c_cyan}Remote version:${_c_reset}  ${_c_bold}v${remote_version}${_c_reset}"
    echo ""

    # Simple version comparison (works for X.Y format)
    if [[ "$remote_version" == "$VERSION" ]]; then
        rm -f "$tmp_file"
        msg_success "You are already on the latest version (v${VERSION})."
        log_action "SELF_UPDATE" "already up to date v${VERSION}"
        return 0
    fi

    # Compare versions numerically
    local local_major local_minor remote_major remote_minor
    local_major="${VERSION%%.*}"
    local_minor="${VERSION#*.}"
    remote_major="${remote_version%%.*}"
    remote_minor="${remote_version#*.}"

    local is_newer=false
    if (( remote_major > local_major )); then
        is_newer=true
    elif (( remote_major == local_major && remote_minor > local_minor )); then
        is_newer=true
    fi

    if [[ "$is_newer" != true ]]; then
        rm -f "$tmp_file"
        msg_info "Local version (v${VERSION}) is newer than or equal to remote (v${remote_version})."
        msg_info "No update needed."
        log_action "SELF_UPDATE" "local v${VERSION} >= remote v${remote_version}"
        return 0
    fi

    msg_warn "A newer version is available: v${remote_version}"

    # Show changelog if present in remote script header
    local changelog
    changelog=$(sed -n '/^# Changelog/,/^# ===\|^[^#]/p' "$tmp_file" 2>/dev/null | head -20)
    if [[ -n "$changelog" ]]; then
        echo ""
        msg_bold "What's new:"
        echo "$changelog"
    fi

    echo ""
    local confirm
    read -rp "Update from v${VERSION} to v${remote_version}? [y/N]: " confirm
    if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
        rm -f "$tmp_file"
        msg_info "Update cancelled."
        log_action "SELF_UPDATE" "cancelled by user (v${VERSION} -> v${remote_version})"
        return 0
    fi

    # Backup current script
    local backup_path="${script_path}.backup-v${VERSION}"
    cp "$script_path" "$backup_path"
    msg_info "Backup saved: ${_c_dim}${backup_path}${_c_reset}"

    # Replace current script
    mv -f "$tmp_file" "$script_path"
    chmod +x "$script_path"

    msg_success "Updated from v${VERSION} to v${remote_version}!"
    msg_dim "Backup of previous version: $backup_path"
    msg_info "Restart git-connect to use the new version."

    log_action "SELF_UPDATE" "updated v${VERSION} -> v${remote_version} (backup: $backup_path)"
    return 0
}

# ================================
# Help / usage
# ================================
show_help() {
    msg_header "CNF Git Connect v$VERSION — https://c.nf"
    echo ""
    msg_bold "Usage:"
    echo "  git-connect                        Interactive menu"
    echo "  git-connect ${_c_cyan}<command>${_c_reset} [args]        Direct command"
    echo "  git-connect --dry-run ${_c_cyan}<command>${_c_reset}     Preview without executing"
    echo ""
    msg_bold "Commands:"
    echo "  ${_c_cyan}push${_c_reset} [message]       Stage, commit, and push (with auto-suggest)"
    echo "  ${_c_cyan}fpush${_c_reset} [message]      Force push to remote"
    echo "  ${_c_cyan}pull${_c_reset}                  Pull and merge from remote"
    echo "  ${_c_cyan}clone${_c_reset}                 Clone a repository"
    echo "  ${_c_cyan}diff${_c_reset}                  Quick diff with remote"
    echo "  ${_c_cyan}status${_c_reset}                Detailed comparison"
    echo "  ${_c_cyan}branch${_c_reset}                Branch management"
    echo "  ${_c_cyan}tag${_c_reset}                   Tag management"
    echo "  ${_c_cyan}stash${_c_reset}                 Stash management"
    echo "  ${_c_cyan}log${_c_reset}                   Commit history browser"
    echo "  ${_c_cyan}amend${_c_reset}                 Amend last commit"
    echo "  ${_c_cyan}merge${_c_reset}                 Merge branches"
    echo "  ${_c_cyan}cherry-pick${_c_reset}           Cherry-pick commits"
    echo "  ${_c_cyan}remote${_c_reset}                Multi-remote management"
    echo "  ${_c_cyan}sync${_c_reset}                  Sync local with remote (override)"
    echo "  ${_c_cyan}reset${_c_reset}                 Reset repository (dangerous)"
    echo "  ${_c_cyan}ssh${_c_reset}                   SSH key management"
    echo "  ${_c_cyan}ignore${_c_reset}                .gitignore helper"
    echo "  ${_c_cyan}config${_c_reset}                Configuration settings"
    echo "  ${_c_cyan}conventional${_c_reset}          Conventional commit builder"
    echo "  ${_c_cyan}rebase${_c_reset}                Interactive rebase helper"
    echo "  ${_c_cyan}worktree${_c_reset}              Worktree management"
    echo "  ${_c_cyan}submodule${_c_reset}             Submodule management"
    echo "  ${_c_cyan}bisect${_c_reset}                Bisect helper"
    echo "  ${_c_cyan}undo${_c_reset}                  Undo last action"
    echo "  ${_c_cyan}backup${_c_reset}                Create backup branch"
    echo "  ${_c_cyan}backups${_c_reset}               List backup branches"
    echo "  ${_c_cyan}hooks${_c_reset}                 Git hooks manager"
    echo "  ${_c_cyan}pr${_c_reset}                    PR/Issue helper (gh CLI)"
    echo "  ${_c_cyan}changelog${_c_reset}             Changelog generator"
    echo "  ${_c_cyan}coauthor${_c_reset}              Co-author support"
    echo "  ${_c_cyan}stats${_c_reset}                 Repo statistics dashboard"
    echo "  ${_c_cyan}blame${_c_reset}                 Interactive blame viewer"
    echo "  ${_c_cyan}diffview${_c_reset}              Enhanced diff viewer"
    echo "  ${_c_cyan}flow${_c_reset}                  Git flow helper (feature/release/hotfix)"
    echo "  ${_c_cyan}clean${_c_reset}                 Remove untracked files (with preview)"
    echo "  ${_c_cyan}patch${_c_reset}                 Create/apply patch files"
    echo "  ${_c_cyan}signing${_c_reset}               GPG/SSH commit signing setup"
    echo "  ${_c_cyan}archive${_c_reset}               Create archives or bundles"
    echo "  ${_c_cyan}scan${_c_reset}                  Scan staged files for secrets"
    echo "  ${_c_cyan}health${_c_reset}                Repository health check"
    echo "  ${_c_cyan}export-config${_c_reset}         Export/import settings"
    echo "  ${_c_cyan}update${_c_reset}                Check for and install updates"
    echo "  ${_c_cyan}help${_c_reset}                  Show this help"
    echo ""
    msg_bold "Flags:"
    echo "  ${_c_cyan}--dry-run${_c_reset}             Preview commands without executing"
    echo ""
    msg_dim "Examples:"
    msg_dim "  git-connect push \"fix login bug\""
    msg_dim "  git-connect pull"
    msg_dim "  git-connect --dry-run push"
    msg_dim "  git-connect conventional"
    msg_dim "  git-connect stats"
    msg_dim "  git-connect flow"
    msg_dim "  git-connect scan"
    msg_dim "  git-connect health"
    echo ""
}

# ================================================================
# CLI argument handling — run command directly if args provided
# ================================================================
# Parse --dry-run flag before command
CLI_ARGS=("$@")
CLI_COMMAND=""
CLI_ARG=""

for arg in "${CLI_ARGS[@]}"; do
    case "$arg" in
        --dry-run)
            DRY_RUN=true
            ;;
        *)
            if [ -z "$CLI_COMMAND" ]; then
                CLI_COMMAND="$arg"
            elif [ -z "$CLI_ARG" ]; then
                CLI_ARG="$arg"
            fi
            ;;
    esac
done

if $DRY_RUN && [ -n "$CLI_COMMAND" ]; then
    msg_warn "DRY-RUN mode: commands will be previewed, not executed"
    echo ""
fi

if [ -n "$CLI_COMMAND" ]; then
    case "$CLI_COMMAND" in
        help|--help|-h)
            show_help
            exit 0
            ;;
        version|--version|-v)
            echo "CNF Git Connect v$VERSION — https://c.nf"
            exit 0
            ;;
        ssh)
            ssh_management_menu
            exit 0
            ;;
        ignore)
            if [ -d ".git" ]; then
                gitignore_helper
            else
                msg_error "Not a git repository"
            fi
            exit 0
            ;;
        config)
            config_management
            exit 0
            ;;
    esac

    # Commands below require a git repo (or will init/clone one)
    if [ "$CLI_COMMAND" = "clone" ]; then
        clone_repo
        exit 0
    fi

    # All other commands need an existing repo
    if [ ! -d ".git" ]; then
        msg_error "Not a git repository. Run 'git-connect' (no args) to init/clone."
        exit 1
    fi

    # Load credentials
    if [ -f "$CACHE_FILE" ]; then
        # shellcheck disable=SC1090
        source "$CACHE_FILE"
    fi

    if [ -z "${USERNAME:-}" ] || [ -z "${EMAIL:-}" ]; then
        msg_error "No cached credentials. Run 'git-connect' (no args) first to set up."
        exit 1
    fi
    REPO_NAME="${REPO_NAME:-$DIR_NAME}"

    # Configure git
    git config --local user.name "$USERNAME"
    git config --local user.email "$EMAIL"
    git remote remove origin 2>/dev/null || true
    git remote add origin "git@github-$USERNAME:$USERNAME/$REPO_NAME.git"

    CURRENT_BRANCH=$(git branch --show-current || echo "main")

    case "$CLI_COMMAND" in
        push)
            log_action "CLI_PUSH" "$CLI_ARG"
            if ! selective_stage; then
                if ! git rev-parse HEAD >/dev/null 2>&1; then
                    msg_error "Nothing to stage or push."
                    exit 1
                fi
                msg_info "Pushing existing commits..."
            elif ! git rev-parse HEAD >/dev/null 2>&1; then
                COMMIT_MSG="${CLI_ARG:-}"
                if [ -z "$COMMIT_MSG" ]; then prompt_commit_message; fi
                run_git commit -m "$COMMIT_MSG"
            elif ! git diff --staged --quiet 2>/dev/null; then
                COMMIT_MSG="${CLI_ARG:-}"
                if [ -z "$COMMIT_MSG" ]; then prompt_commit_message; fi
                run_git commit -m "$COMMIT_MSG"
            else
                msg_info "No new changes to commit. Pushing existing commits..."
            fi
            if run_git push -u origin "$CURRENT_BRANCH"; then
                msg_success "Pushed to $CURRENT_BRANCH!"
            else
                msg_error "Push failed"
                exit 1
            fi
            ;;
        fpush)
            log_action "CLI_FPUSH" "$CLI_ARG"
            msg_warn "Force push will OVERWRITE remote!"
            read -rp "Continue? (yes/no): " CONFIRM
            if [ "$CONFIRM" = "yes" ]; then
                run_git add .
                if ! git rev-parse HEAD >/dev/null 2>&1 || ! git diff --staged --quiet 2>/dev/null; then
                    COMMIT_MSG="${CLI_ARG:-}"
                    if [ -z "$COMMIT_MSG" ]; then prompt_commit_message; fi
                    run_git commit -m "$COMMIT_MSG"
                fi
                run_git push -f origin "$CURRENT_BRANCH"
                msg_success "Force pushed to $CURRENT_BRANCH!"
            else
                echo "Cancelled."
            fi
            ;;
        pull)
            log_action "CLI_PULL"
            pull_and_merge
            ;;
        diff)
            if ! git rev-parse HEAD >/dev/null 2>&1; then
                msg_warn "No commits yet"
            else
                git fetch origin 2>/dev/null || true
                msg_bold "Local vs Remote:"
                git log --oneline "origin/$CURRENT_BRANCH..$CURRENT_BRANCH" 2>/dev/null || msg_info "No remote branch"
                msg_line
                git diff --name-status "origin/$CURRENT_BRANCH" 2>/dev/null || true
            fi
            ;;
        status)
            show_detailed_diff
            ;;
        branch)
            branch_management
            ;;
        tag)
            tag_management
            ;;
        stash)
            stash_management
            ;;
        log)
            commit_history
            ;;
        amend)
            amend_commit
            ;;
        merge)
            perform_merge
            ;;
        sync)
            sync_with_remote
            ;;
        reset)
            reset_repository
            ;;
        cherry-pick|cherrypick|cp)
            cherry_pick_menu
            ;;
        remote|remotes)
            remote_management
            ;;
        conventional|conv)
            conventional_commit
            ;;
        rebase)
            interactive_rebase_helper
            ;;
        worktree|wt)
            worktree_management
            ;;
        submodule|sub)
            submodule_management
            ;;
        bisect)
            bisect_helper
            ;;
        undo)
            undo_last_action
            ;;
        backup)
            auto_backup_branch "manual"
            ;;
        backups)
            list_backups
            ;;
        hooks)
            hooks_manager
            ;;
        pr|issue)
            pr_helper
            ;;
        changelog)
            changelog_generator
            ;;
        coauthor|co-author)
            co_author_support
            ;;
        stats)
            repo_stats_dashboard
            ;;
        blame)
            blame_viewer
            ;;
        diffview|dv)
            diff_viewer
            ;;
        flow)
            git_flow_helper
            ;;
        clean)
            clean_helper
            ;;
        patch)
            patch_management
            ;;
        signing|sign)
            signed_commits_setup
            ;;
        archive|bundle)
            archive_bundle
            ;;
        scan|secret)
            secret_scanner
            ;;
        health)
            repo_health_check
            ;;
        export-config|import-config)
            config_export_import
            ;;
        update)
            self_update
            ;;
        *)
            msg_error "Unknown command: $CLI_COMMAND"
            echo ""
            show_help
            exit 1
            ;;
    esac
    exit 0
fi

# ================================================================
# Interactive mode (no CLI arguments)
# ================================================================
show_banner

# If not a git repository
if [ ! -d ".git" ]; then
    msg_warn "Not a git repository"
    echo "  Current directory: ${_c_bold}$CURRENT_DIR${_c_reset}"
    echo ""
    echo "  ${_c_bold}i)${_c_reset} Initialize a new repo here"
    echo "  ${_c_bold}c)${_c_reset} Clone an existing remote repo"
    echo "  ${_c_bold}s)${_c_reset} SSH key management"
    echo "  ${_c_bold}q)${_c_reset} Quit"
    read -rp "(i/c/s/q): " INIT_MODE

    case "$INIT_MODE" in
        i|I)
            git init -b main
            git config --global --add safe.directory "$CURRENT_DIR" 2>/dev/null || true
            msg_success "Git repository initialized with 'main' as default branch"
            msg_success "Added $CURRENT_DIR to safe directories"
            log_action "INIT" "$CURRENT_DIR"
            echo ""
            ;;
        c|C)
            clone_repo
            ;;
        s|S)
            ssh_management_menu
            echo ""
            msg_info "Run the script again to continue with git operations."
            exit 0
            ;;
        *)
            echo "Bye."
            exit 1
            ;;
    esac
fi

# Load or ask credentials
if [ -f "$CACHE_FILE" ]; then
    # shellcheck disable=SC1090
    source "$CACHE_FILE"
    msg_header "Saved Credentials"
    echo "  Username:   ${_c_bold}${USERNAME:-}${_c_reset}"
    echo "  Email:      ${_c_bold}${EMAIL:-}${_c_reset}"
    echo "  Repository: ${_c_bold}${REPO_NAME:-$DIR_NAME}${_c_reset}"

    read -rp "Use these credentials? (y/n): " USE_CACHED
    if [[ ! "$USE_CACHED" =~ ^[yY]$ ]]; then
        read -rp "Enter GitHub username: " USERNAME
        read -rp "Enter email: " EMAIL
        read -rp "Enter repository name (default: $DIR_NAME): " REPO_NAME
        REPO_NAME=${REPO_NAME:-$DIR_NAME}
        save_credentials "$USERNAME" "$EMAIL" "$REPO_NAME"
    fi
else
    read -rp "Enter GitHub username: " USERNAME
    read -rp "Enter email: " EMAIL
    read -rp "Enter repository name (default: $DIR_NAME): " REPO_NAME
    REPO_NAME=${REPO_NAME:-$DIR_NAME}
    save_credentials "$USERNAME" "$EMAIL" "$REPO_NAME"
fi

# Check SSH setup
ensure_ssh_setup "$USERNAME" "$EMAIL"

# Configure git local user
git config --local user.name "$USERNAME"
git config --local user.email "$EMAIL"

# Ensure origin remote
git remote remove origin 2>/dev/null || true
git remote add origin "git@github-$USERNAME:$USERNAME/$REPO_NAME.git"

# Report connection status
msg_header "CNF Git Connect — Connected"
echo "  User:       ${_c_bold}$USERNAME${_c_reset} <$EMAIL>"
echo "  Repository: ${_c_bold}$REPO_NAME${_c_reset}"
echo "  Remote:     ${_c_dim}git@github-$USERNAME:$USERNAME/$REPO_NAME.git${_c_reset}"

CURRENT_BRANCH=$(git branch --show-current || echo "")
if [ -z "$CURRENT_BRANCH" ]; then
    CURRENT_BRANCH="main"
    echo "  Branch:     ${_c_yellow}No commits yet (will create main)${_c_reset}"
else
    echo "  Branch:     ${_c_green}$CURRENT_BRANCH${_c_reset}"
fi

msg_line
msg_dim "Git Status:"
git status -s 2>/dev/null || echo "No commits yet"
echo ""

# ================================
# Main menu (category-based v5.0)
# ================================
show_mini_graph
MENU_ACTION=""
category_menu
ACTION="$MENU_ACTION"

# Quit if user chose q
if [[ "$ACTION" == "q" ]]; then
    echo "Bye."
    exit 0
fi

case $ACTION in
    1)
        # Normal push with selective staging
        log_action "PUSH" "normal"
        if ! selective_stage; then
            if ! git rev-parse HEAD >/dev/null 2>&1; then
                msg_error "Nothing to stage or push."
                exit 0
            fi
            msg_info "Pushing existing commits..."
        elif ! git rev-parse HEAD >/dev/null 2>&1; then
            msg_info "Creating first commit..."
            prompt_commit_message
            run_git commit -m "$COMMIT_MSG"
        elif git diff --staged --quiet 2>/dev/null; then
            msg_info "No new changes to commit."
            msg_info "Attempting to push existing commits..."
        else
            prompt_commit_message
            run_git commit -m "$COMMIT_MSG"
        fi

        if run_git push -u origin "$CURRENT_BRANCH"; then
            msg_success "Successfully pushed to $CURRENT_BRANCH!"
            save_credentials "$USERNAME" "$EMAIL" "$REPO_NAME"
        else
            msg_error "Push failed. Possible causes:"
            echo "  1) Repository doesn't exist on GitHub"
            echo "  2) SSH key not configured or not added to GitHub"
            echo "  3) Use option 2 (Force push) if remote exists but diverged"
            echo ""
            read -rp "Check/setup SSH key? (y/n): " CHECK_SSH
            if [[ "$CHECK_SSH" =~ ^[yY]$ ]]; then
                setup_ssh_key "$USERNAME" "$EMAIL"
            fi
        fi
        ;;
    2)
        # Force push
        log_action "PUSH" "force"
        msg_warn "Force push will OVERWRITE remote!"
        read -rp "Continue? (yes/no): " CONFIRM
        if [ "$CONFIRM" = "yes" ]; then
            run_git add .
            if ! git rev-parse HEAD >/dev/null 2>&1; then
                prompt_commit_message
                run_git commit -m "$COMMIT_MSG"
            elif ! git diff --staged --quiet 2>/dev/null; then
                prompt_commit_message
                run_git commit -m "$COMMIT_MSG"
            fi
            run_git push -f origin "$CURRENT_BRANCH" && {
                msg_success "Force pushed to $CURRENT_BRANCH!"
                save_credentials "$USERNAME" "$EMAIL" "$REPO_NAME"
            }
        else
            echo "Cancelled."
        fi
        ;;
    3)
        # Change branch
        log_action "BRANCH_PUSH"
        if ! git rev-parse HEAD >/dev/null 2>&1; then
            msg_warn "No commits yet. Creating first commit..."
            git add .
            read -rp "Enter commit message: " COMMIT_MSG
            git commit -m "$COMMIT_MSG"
        fi

        echo "  1) Rename current branch to 'main'"
        echo "  2) Create new 'main' branch"
        echo "  3) Switch to existing branch"
        echo "  4) Create new branch with custom name"
        read -rp "Choose (1/2/3/4): " BRANCH_OPT
        case $BRANCH_OPT in
            1) git branch -m main; CURRENT_BRANCH="main" ;;
            2) git checkout -b main; CURRENT_BRANCH="main" ;;
            3)
                echo "Available branches:"
                git branch
                read -rp "Enter branch name: " BRANCH_NAME
                git checkout "$BRANCH_NAME"
                CURRENT_BRANCH="$BRANCH_NAME"
                ;;
            4)
                read -rp "Enter new branch name: " BRANCH_NAME
                git checkout -b "$BRANCH_NAME"
                CURRENT_BRANCH="$BRANCH_NAME"
                ;;
            *) echo "Cancelled." ;;
        esac
        git add .
        if ! git diff --staged --quiet 2>/dev/null; then
            read -rp "Enter commit message: " COMMIT_MSG
            git commit -m "$COMMIT_MSG"
        fi
        git push -u origin "$CURRENT_BRANCH" && {
            msg_success "Pushed to $CURRENT_BRANCH!"
            save_credentials "$USERNAME" "$EMAIL" "$REPO_NAME"
        }
        ;;
    4)
        # Check differences
        if ! git rev-parse HEAD >/dev/null 2>&1; then
            msg_warn "No commits yet in this repository"
        else
            msg_info "Fetching remote..."
            git fetch origin 2>/dev/null || echo "Remote not accessible or doesn't exist yet"
            msg_bold "Local vs Remote differences:"
            git log --oneline "origin/$CURRENT_BRANCH..$CURRENT_BRANCH" 2>/dev/null || msg_info "No remote branch to compare"
            msg_line
            msg_bold "Files different from remote:"
            git diff --name-status "origin/$CURRENT_BRANCH" 2>/dev/null || msg_info "No remote branch to compare"
        fi
        ;;
    5)  pull_and_merge ;;
    6)  perform_merge ;;
    7)  show_detailed_diff ;;
    8)  reset_repository ;;
    9)  clone_repo ;;
    10) sync_with_remote ;;
    11) ssh_management_menu ;;
    12) branch_management ;;
    13) tag_management ;;
    14) stash_management ;;
    15) commit_history ;;
    16) amend_commit ;;
    17) gitignore_helper ;;
    18) cherry_pick_menu ;;
    19) remote_management ;;
    20) config_management ;;
    21) conventional_commit ;;
    22) interactive_rebase_helper ;;
    23) worktree_management ;;
    24) submodule_management ;;
    25) bisect_helper ;;
    26) undo_last_action ;;
    27)
        echo "  1) Create backup of current branch"
        echo "  2) List all backups"
        read -rp "Choose (1/2): " BACKUP_OPT
        case $BACKUP_OPT in
            1) auto_backup_branch "manual" ;;
            2) list_backups ;;
            *) msg_warn "Cancelled." ;;
        esac
        ;;
    28) hooks_manager ;;
    29) pr_helper ;;
    30) changelog_generator ;;
    31) co_author_support ;;
    32) repo_stats_dashboard ;;
    33) blame_viewer ;;
    34) diff_viewer ;;
    35) git_flow_helper ;;
    36) clean_helper ;;
    37) patch_management ;;
    38) signed_commits_setup ;;
    39) archive_bundle ;;
    40) secret_scanner ;;
    41) repo_health_check ;;
    42) config_export_import ;;
    43) self_update ;;
    *)
        msg_warn "Invalid option"
        ;;
esac

# Track command usage for quick actions (if action was valid)
if [[ -n "$ACTION" && "$ACTION" != "q" ]]; then
    track_command_usage "$ACTION"
fi
