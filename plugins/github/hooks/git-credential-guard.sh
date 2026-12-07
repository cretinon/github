#!/bin/bash
#
# ECA `preToolCall` hook of the github plugin.
#
# Contract with ECA:
#   stdin  : the hook JSON; `tool_input.command` holds the command line of the call
#   stdout : silent when the call is allowed, otherwise one JSON object denying it
#   stderr : diagnostics only
#
# Why the denial exists: the global configuration sets `credential.helper=netrc`, and that
# helper decrypts `~/.authinfo.gpg` with gpg. No non-interactive shell holds that passphrase:
# gpg asks through a pinentry that takes over the terminal the editor runs in, the editor
# breaks, and the call fails anyway on `gpg: decryption failed: Bad session key`. A git call
# that may reach a remote therefore has to replace the helper, as `github:push` step 3 does.
#
# The guard is best effort: it reads the command line the agent passes, so a remote reached
# through a script, a Makefile or an alias is invisible to it. The wrappers a command may hide
# behind are looked through (`timeout 30`, `nice -n 5`, `bash -c`, a subshell), never the body of
# the script they run.
#
# Standalone: ECA runs this file without the my_warp runtime, so the validation helpers and
# the telemetry hooks of the shell library do not apply.

set -o pipefail

HOOK_NAME="git-credential-guard"

# The git subcommands that answer over a network, and so may consult the credential helper.
NETWORK_SUBCOMMANDS=" push fetch pull clone ls-remote send-pack fetch-pack credential "

# The subcommands that answer over a network only for some of their arguments.
NETWORK_ARGUMENTS_REMOTE=" update prune show "
NETWORK_ARGUMENTS_SUBMODULE=" update add "

# call: _hook_log ($1:message)
# description: Writes one diagnostic line to stderr, so stdout stays reserved for the hook answer.
# example: _hook_log "denied git push"
# return: `0` — always.
_hook_log () {
    printf '[%s] %s\n' "$HOOK_NAME" "$1" >&2

    return 0
}

# call: _hook_answer ($1:context) ($2:message)
# description: Prints the single JSON object ECA reads from the hook — a denial carrying the reason for the model and a one-line message for the owner.
# example: _hook_answer "reason" "Blocked: ..."
# return: `0` — the answer was printed as one line of JSON.
# return: `1` — a message is empty or `jq` is missing, so nothing was printed.
_hook_answer () {
    local __context="$1"
    local __message="$2"

    if [ -z "$__context" ] || [ -z "$__message" ]; then
        _hook_log "ANSWER: empty context or message, unable to answer"
        return 1
    fi

    if ! command -v jq >/dev/null 2>&1; then
        _hook_log "JQ: not installed, unable to answer"
        return 1
    fi

    jq -cn --arg context "$__context" --arg message "$__message" \
        '{approval: "deny", additionalContext: $context, systemMessage: $message}'

    return 0
}

# call: _hook_command ($1:payload)
# description: Prints the `tool_input.command` of the hook JSON, the field both the shell tool and the git tool carry.
# example: _hook_command "$__payload"
# return: `0` — the command line was printed.
# return: `1` — empty payload, `jq` missing, or no usable `command`.
_hook_command () {
    local __payload="$1"
    local __result

    if [ -z "$__payload" ]; then
        return 1
    fi

    if ! command -v jq >/dev/null 2>&1; then
        return 1
    fi

    __result=$(printf '%s' "$__payload" | jq -r '.tool_input.command // empty' 2>/dev/null)

    if [ -z "$__result" ]; then
        return 1
    fi

    printf '%s\n' "$__result"

    return 0
}

# call: _hook_authinfo ($1:command)
# description: Reports whether a command line runs gpg on the authinfo or netrc file of the owner, which is the other way to reach the passphrase prompt. The `gpg` of a file name such as `~/.authinfo.gpg` is not an invocation, so the pattern asks for a command word.
# example: _hook_authinfo "gpg --decrypt ~/.authinfo.gpg"   # -> true
# example: _hook_authinfo "file ~/.authinfo.gpg"            # -> false, the ciphertext is read, not decrypted
# return: `0` — the command line runs gpg and names the file.
# return: `1` — it names neither, or the file without a gpg call.
_hook_authinfo () {
    local __command="$1"
    local __pattern='(^|[[:space:];&|(/])(gpg|gpg2)([[:space:]]|$)'
    local __found=1

    case "$__command" in
        *authinfo*|*netrc*) ;;
        *) return 1 ;;
    esac

    if [[ "$__command" =~ $__pattern ]]; then
        __found=0
    fi

    return "$__found"
}

# call: _hook_segments ($1:command)
# description: Splits a command line into its simple commands on `;`, `&&`, `||`, `|`, newlines, and on a subshell or a command substitution, so each one is inspected on its own.
# example: _hook_segments "git status && git push origin main"
# example: _hook_segments 'echo "$(git ls-remote origin)"'    # -> echo "$  /  git ls-remote origin)"
# return: `0` — one simple command per line.
_hook_segments () {
    printf '%s' "$1" | sed -e 's/&&/\n/g' -e 's/||/\n/g' -e 's/[;|]/\n/g' -e 's/(/\n/g' -e 's/`/\n/g'

    return 0
}

# call: _hook_subcommand ($1:segment)
# description: Prints `SUBCMD ARG` of one simple command, where SUBCMD is the git subcommand and ARG the word after it, both empty when the segment runs no git. The wrappers in front of the command, and the options they take, are looked through, so `timeout 30 git push` names `push` as `git push` does.
# example: _hook_subcommand "git -C /root/git/mcp -c credential.helper= push origin main"  # -> push origin
# example: _hook_subcommand "timeout 30 git -C /root/git/mcp ls-remote origin"             # -> ls-remote origin
# example: _hook_subcommand "read -ra x <<< y"                                            # -> " "
# return: `0` — the two fields were printed, possibly empty.
_hook_subcommand () {
    local LC_ALL=C
    local -a __words=()
    local __word
    local __index=0
    local __count
    local __result=" "

    read -ra __words <<< "$(printf '%s' "$1" | tr -d "\"'()\`\$")"
    __count=${#__words[@]}

    # Skip the wrappers, their options and the assignments that precede the command itself.
    while [ "$__index" -lt "$__count" ]; do
        __word="${__words[$__index]}"

        if [ "${__word##*/}" = "git" ]; then
            break
        fi

        case "$__word" in
            [A-Za-z_]*=*|env|sudo|command|exec|eval|nohup|time|nice|ionice|timeout|stdbuf|flock|setsid|chrt|taskset|xargs|sh|bash|dash|zsh|ksh|ash|if|then|elif|else|while|until|do|'!'|'{'|'(') __index=$((__index + 1)) ;;
            -*|+[0-9]*|[0-9]*|[0-9.]*[smhd]|/*|./*|../*) __index=$((__index + 1)) ;;
            *) break ;;
        esac
    done

    if [ "$__index" -lt "$__count" ] && [ "${__words[$__index]##*/}" = "git" ]; then
        __index=$((__index + 1))

        # Skip the global options of git, and the value of the ones that take an argument.
        while [ "$__index" -lt "$__count" ]; do
            __word="${__words[$__index]}"
            case "$__word" in
                -C|-c|--git-dir|--work-tree|--namespace|--exec-path|--config-env|--super-prefix)
                    __index=$((__index + 2)) ;;
                -*) __index=$((__index + 1)) ;;
                *) break ;;
            esac
        done

        if [ "$__index" -lt "$__count" ]; then
            __result="${__words[$__index]} ${__words[$((__index + 1))]:-}"
        fi
    fi

    printf '%s\n' "$__result"

    return 0
}

# call: _hook_reaches_remote ($1:subcommand) ($2:argument)
# description: Reports whether a git subcommand, or one of its arguments, is one that answers over a network.
# example: _hook_reaches_remote push origin      # -> true
# example: _hook_reaches_remote remote -v        # -> false, a listing stays local
# example: _hook_reaches_remote remote update    # -> true
# return: `0` — the call reaches a remote.
# return: `1` — it stays local, or the subcommand is empty.
_hook_reaches_remote () {
    local __subcommand="$1"
    local __argument="$2"
    local __found=1

    if [ -z "$__subcommand" ]; then
        return 1
    fi

    case "$NETWORK_SUBCOMMANDS" in
        *" $__subcommand "*) __found=0 ;;
    esac

    case "$__subcommand" in
        remote)
            case "$NETWORK_ARGUMENTS_REMOTE" in *" $__argument "*) __found=0 ;; esac ;;
        submodule)
            case "$NETWORK_ARGUMENTS_SUBMODULE" in *" $__argument "*) __found=0 ;; esac ;;
    esac

    return "$__found"
}

# call: main ()
# description: Reads the hook JSON and denies the call when it may reach the credential helper of the owner, or decrypt the file behind it.
# example: echo '{"tool_input":{"command":"git push origin main"}}' | git-credential-guard.sh
# return: `0` — silent when the call is allowed, otherwise the denial was printed.
main () {
    local __payload
    local __command
    local __segment
    local __field
    local __subcommand
    local __argument
    local __answered=0

    __payload=$(cat)

    if ! __command=$(_hook_command "$__payload"); then
        __answered=1
    fi

    if [ "$__answered" -eq 0 ] && _hook_authinfo "$__command"; then
        _hook_answer \
            "This command decrypts the authinfo file of the owner with gpg. The passphrase is not available to a non-interactive shell: gpg asks through a pinentry that takes over the terminal the editor runs in, which breaks the editor. The GitHub token is already in the environment as GITHUB_PERSONAL_ACCESS_TOKEN and the github tools read GitHub without it: never decrypt that file, never search inside it, and never ask the owner for its passphrase." \
            "Blocked: decrypting the authinfo file would prompt for your passphrase and break the editor." \
            || _hook_log "ANSWER: the denial could not be printed, the call proceeds"
        __answered=1
    fi

    if [ "$__answered" -eq 0 ]; then
        # One replaced helper anywhere in the line makes the call safe, whatever it runs.
        case "$__command" in
            *credential.helper*) __answered=1 ;;
        esac
    fi

    if [ "$__answered" -eq 0 ]; then
        while IFS= read -r __segment || [ -n "$__segment" ]; do
            __field=$(_hook_subcommand "$__segment")
            __subcommand="${__field%% *}"
            __argument="${__field#* }"

            if ! _hook_reaches_remote "$__subcommand" "$__argument"; then
                continue
            fi

            _hook_log "DENY: git $__subcommand reaches a remote without a replaced credential helper"

            _hook_answer \
                "This git call can reach the remote, so git would consult the global credential.helper=netrc, and that helper decrypts the authinfo file of the owner with gpg: the pinentry it starts takes over the terminal the editor runs in and breaks the editor, and the call fails anyway on 'gpg: decryption failed: Bad session key'. Re-run it with the helper replaced, exactly as github:push step 3 does: export GIT_TERMINAL_PROMPT=0, then git -C <repo> -c credential.helper= -c credential.helper='!f() { echo username=x-access-token; echo \"password=\$GITHUB_PERSONAL_ACCESS_TOKEN\"; }; f' $__subcommand ... . To read state from GitHub instead of the remote, use the github tools: github__get_commit, github__list_commits, github__list_branches, github__get_file_contents. A call that never leaves the disk, such as a clone of a local path, is allowed once it carries -c credential.helper=." \
                "Blocked: git $__subcommand would decrypt your authinfo through the netrc helper and draw a passphrase prompt over your editor. Re-run with -c credential.helper=, or use the github tools." \
                || _hook_log "ANSWER: the denial could not be printed, the call proceeds"

            break
        done < <(_hook_segments "$__command")
    fi

    return 0
}

main "$@"
