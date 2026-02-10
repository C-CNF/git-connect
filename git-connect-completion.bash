# Source this file in .bashrc: source ~/.git-connect-completion.bash

_git_connect_completions() {
    local cur prev commands

    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]}"

    commands="push fpush pull clone diff status branch tag stash log amend merge sync reset ssh ignore config cherry-pick remote conventional rebase worktree submodule bisect undo backup backups hooks pr issue changelog coauthor stats blame diffview flow clean patch signing archive health scan export-config import-config update help version"

    case "${cur}" in
        -*)
            COMPREPLY=($(compgen -W "--dry-run" -- "${cur}"))
            return 0
            ;;
    esac

    if [[ "${prev}" == "git-connect" || "${prev}" == "--dry-run" ]]; then
        COMPREPLY=($(compgen -W "${commands}" -- "${cur}"))
        return 0
    fi
}

complete -F _git_connect_completions git-connect
