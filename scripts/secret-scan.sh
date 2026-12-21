#!/bin/bash
#
# secret-scan.sh: block commits that contain an API key or a token-like string.
#
#   scripts/secret-scan.sh            Scan the Git index, which is what the next
#                                     commit will contain. This is the pre-commit mode.
#   scripts/secret-scan.sh --history  Scan every commit reachable from any ref,
#                                     and the index. Run before the first push.
#
# Three checks, each applied to every tracked file:
#
#   1. Config/Secrets.xcconfig itself must not be tracked.
#   2. No file may contain a value assigned in Config/Secrets.xcconfig.
#      This is an exact match, covers binary files, and cannot be waived.
#   3. No text file may contain a long token-like string: a run of 32 or more
#      characters from [A-Za-z0-9_-] that is either all hexadecimal or mixes
#      lowercase, uppercase, and digits.
#
# Check 3 is a heuristic. If it flags something that is certainly not a secret,
# put the marker "secret-scan:allow" on the same line. The marker never waives
# check 2.
#
# The script never prints a secret or a flagged string, only where it was found.
# Exit status: 0 clean, 1 findings, 2 usage or environment error.

set -u
set -o pipefail

readonly SECRETS_FILE="Config/Secrets.xcconfig"
readonly ALLOW_MARKER="secret-scan:allow"
readonly MIN_VALUE_LENGTH=6
readonly MIN_TOKEN_LENGTH=32

mode="index"
case "${1:-}" in
    "") ;;
    --history) mode="history" ;;
    *)
        echo "usage: $0 [--history]" >&2
        exit 2
        ;;
esac

repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
    echo "secret-scan: not inside a Git repository" >&2
    exit 2
}
cd "$repo_root" || exit 2

findings=0

report() {
    printf 'secret-scan: %s\n' "$1" >&2
    findings=$((findings + 1))
}

# Prints each value assigned in the secrets file, one per line.
# Values shorter than MIN_VALUE_LENGTH are skipped: they are empty placeholders
# or too short to match without false alarms.
secret_values() {
    [ -f "$SECRETS_FILE" ] || return 0
    sed -nE 's/^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*=[[:space:]]*//p' "$SECRETS_FILE" \
        | sed -E 's/[[:space:]]+$//' \
        | awk -v min="$MIN_VALUE_LENGTH" 'length($0) >= min'
}

# Runs git grep and prints its output. git grep exits 1 when nothing matches;
# any higher status is a real failure, and the scan must not pass silently.
checked_grep() {
    local output status
    output="$(git grep "$@")"
    status=$?
    if [ "$status" -gt 1 ]; then
        echo "secret-scan: git grep failed with status $status; refusing to continue" >&2
        exit 2
    fi
    printf '%s' "$output"
}

# Scans one tree. With no argument it scans the index; otherwise the argument
# is a commit.
scan_tree() {
    local commit="${1:-}"
    local label location_fields
    local -a where

    if [ -z "$commit" ]; then
        label="the index"
        where=(--cached)
        location_fields=2 # path:line:
    else
        label="commit ${commit:0:7}"
        where=("$commit")
        location_fields=3 # commit:path:line:
    fi

    # Check 1: the secrets file must not be tracked.
    if [ -z "$commit" ]; then
        if git ls-files --error-unmatch -- "$SECRETS_FILE" >/dev/null 2>&1; then
            report "$SECRETS_FILE is staged or tracked in $label"
        fi
    elif [ -n "$(git ls-tree -r --name-only "$commit" -- "$SECRETS_FILE")" ]; then
        report "$SECRETS_FILE is tracked in $label"
    fi

    # Check 2: exact secret values. Only file names are printed.
    if [ -n "$(secret_values | head -n 1)" ]; then
        local hits
        hits="$(checked_grep -l -F -f <(secret_values) "${where[@]}" --)" || exit 2
        if [ -n "$hits" ]; then
            while IFS= read -r hit; do
                report "a value from $SECRETS_FILE appears in ${hit#"$commit":} ($label)"
            done <<<"$hits"
        fi
    fi

    # Check 3: long token-like strings in text files.
    local lines tokens
    lines="$(checked_grep -I -n -E -e "[A-Za-z0-9_-]{$MIN_TOKEN_LENGTH,}" "${where[@]}" --)" || exit 2
    tokens="$(
        printf '%s\n' "$lines" \
            | awk -v min="$MIN_TOKEN_LENGTH" -v marker="$ALLOW_MARKER" -v fields="$location_fields" '
                index($0, marker) { next }
                {
                    location = ""
                    rest = $0
                    for (i = 0; i < fields; i++) {
                        colon = index(rest, ":")
                        if (colon == 0) break
                        location = location substr(rest, 1, colon)
                        rest = substr(rest, colon + 1)
                    }
                    while (match(rest, /[A-Za-z0-9_-]+/)) {
                        token = substr(rest, RSTART, RLENGTH)
                        rest = substr(rest, RSTART + RLENGTH)
                        if (length(token) < min) continue
                        is_hex = (token ~ /^[0-9a-fA-F]+$/)
                        is_mixed = (token ~ /[a-z]/ && token ~ /[A-Z]/ && token ~ /[0-9]/)
                        if (is_hex || is_mixed) {
                            printf "%s token-like string of %d characters\n", location, length(token)
                        }
                    }
                }'
    )"
    if [ -n "$tokens" ]; then
        while IFS= read -r token; do
            report "${token#"$commit":} ($label)"
        done <<<"$tokens"
    fi
}

scan_tree

if [ "$mode" = "history" ]; then
    commits="$(git rev-list --all)" || exit 2
    for commit in $commits; do
        scan_tree "$commit"
    done
fi

if [ "$findings" -gt 0 ]; then
    {
        echo
        echo "secret-scan: BLOCKED, $findings finding(s)."
        echo "Remove the secret and try again. Do not bypass this check with --no-verify."
        echo "If a real key reached a commit, follow \"If a key leaks\" in docs/SECURITY.md."
    } >&2
    exit 1
fi

if [ "$mode" = "history" ]; then
    echo "secret-scan: clean (index and $(git rev-list --all --count) commits)."
else
    echo "secret-scan: clean."
fi
exit 0
