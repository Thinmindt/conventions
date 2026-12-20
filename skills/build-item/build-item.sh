#!/bin/bash
# version: says in one line when the installed plugin is behind the marketplace's latest, which is
#        the manifest on its repository's default branch; silent when it is current.
# locate <item-id>: prints the item's file and its project's documents in the Project Manager's
#        workbench, and refuses an item whose state is not ToDo or In progress.
# gates: runs the repository's own gate, scripts/check.sh.
# cites [<commit>]: checks every file:line in the text on stdin against the commit (HEAD by
#        default): the file is tracked, the path names one file, the lines exist.
# report <item-id>: reads the Build report on stdin, adds the session's Usage line (usage.py) and
#        writes both to <exports>/builds/<timestamp>-<item-id>.md, where the Project Manager reads
#        them, and prints the Usage line. Without an exports path it prints the block and the line
#        and exits non-zero, so the owner can paste them instead.
# The workbench path is $WORKBENCH, or the one line of
# ${XDG_CONFIG_HOME:-~/.config}/conventions/workbench; the exports path is $EXPORTS, or the one
# line of ${XDG_CONFIG_HOME:-~/.config}/conventions/exports. Each is its own file.
set -euo pipefail

# The lines every Build report starts with, after its "Build report, <item-id>" title.
report_fields=("Branch:" "Rounds:" "Criteria:" "Live checks:" "Practices:" "Gates:" "Lessons:" "Out of scope, seen:" "Documents:" "Retrospective:" "Next:")

# The value of one string key in the plugin manifest on stdin.
manifest_value() {
    sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p"
}

# Whether version $1 is older than version $2.
behind() {
    [ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | head -n1)" = "$1" ]
}

# The timestamp that names a report file. SOURCE_DATE_EPOCH fixes it, for tests.
stamp() {
    if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then
        date -u -d "@$SOURCE_DATE_EPOCH" +%Y-%m-%dT%H%M%SZ
    else
        date -u +%Y-%m-%dT%H%M%SZ
    fi
}

# Whether some line of $2 starts with $1.
has_line() {
    local line
    while IFS= read -r line; do
        case $line in "$1"*) return 0 ;; esac
    done <<<"$2"
    return 1
}

# A path the owner configures outside every project: the variable named by $2, or the one line
# of ${XDG_CONFIG_HOME:-~/.config}/conventions/$1. Each path has its own file.
configured() {
    local name=$1 var=$2 config=${XDG_CONFIG_HOME:-$HOME/.config}/conventions/$1
    if [ -n "${!var:-}" ]; then
        printf '%s\n' "${!var}"
    elif [ -f "$config" ]; then
        head -n1 "$config"
    else
        echo "no $name configured: set $var, or write its path as the one line of $config" >&2
        exit 2
    fi
}

# The value of one key in a file's YAML front matter; empty when absent.
frontmatter() {
    awk -v key="$1:" '
        NR == 1 && $0 != "---" { exit }
        NR > 1 && $0 == "---" { exit }
        $1 == key { sub(/^[^:]*:[ \t]*/, ""); print; exit }
    ' "$2"
}

case ${1:-} in
version)
    manifest=$(dirname "$0")/../../.claude-plugin/plugin.json
    installed=$(manifest_value version <"$manifest")
    repository=$(manifest_value repository <"$manifest")
    latest=$(curl -fsSL "$repository/raw/HEAD/.claude-plugin/plugin.json" | manifest_value version)
    if behind "$installed" "$latest"; then
        echo "conventions $installed is installed and the marketplace has $latest: run claude plugin marketplace update conventions, then claude plugin update conventions@conventions"
    fi
    ;;
locate)
    id=${2:-}
    [ -n "$id" ] || { echo "usage: build-item.sh locate <item-id>" >&2; exit 2; }
    wb=$(configured workbench WORKBENCH)
    [ -d "$wb" ] || { echo "workbench not found at $wb" >&2; exit 2; }
    project=${id%-*}
    item=$wb/projects/$project/items/$id.md
    [ -f "$item" ] || { echo "no item $id: expected $item" >&2; exit 1; }
    state=$(frontmatter state "$item")
    case $state in
    ToDo | "In progress") ;;
    *)
        echo "item $id is ${state:-without a state}, not ToDo or In progress; the Project Manager moves it first" >&2
        exit 1
        ;;
    esac
    echo "item=$item"
    echo "project=$wb/projects/$project"
    echo "lessons=$wb/review-lessons.md"
    echo "projects=$wb/projects.md"
    ;;
gates)
    if [ ! -f scripts/check.sh ]; then
        echo "no gate found: no scripts/check.sh; run what the item's definition of done names" >&2
        exit 1
    fi
    echo "== bash scripts/check.sh"
    bash scripts/check.sh
    ;;
cites)
    python3 -I "$(dirname "$0")/cites.py" "${@:2}"
    ;;
report)
    id=${2:-}
    [ -n "$id" ] || { echo "usage: build-item.sh report <item-id> < report" >&2; exit 2; }
    block=$(cat)
    [ -n "$block" ] || { echo "no report on stdin" >&2; exit 2; }
    missing=()
    for field in "Build report, $id" "${report_fields[@]}"; do
        has_line "$field" "$block" || missing+=("$field")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        echo "not a Build report for $id: no line starts with ${missing[*]}" >&2
        exit 1
    fi
    usage=$(python3 -I "$(dirname "$0")/usage.py") || usage="Usage: not measured: usage.py failed"
    block=$(printf '%s\n%s' "$block" "$usage")
    # From here on, a failure prints the block so nothing is lost: the owner pastes it instead.
    if ! exports=$(configured exports EXPORTS); then
        printf '%s\n' "$block"
        exit 2
    fi
    if [ ! -d "$exports" ]; then
        echo "exports folder not found at $exports" >&2
        printf '%s\n' "$block"
        exit 2
    fi
    # Not mkdir -p: on a UNC path like //host/share/exports it tries to create //host and fails.
    [ -d "$exports/builds" ] || mkdir "$exports/builds"
    file=$exports/builds/$(stamp)-$id.md
    printf '%s\n' "$block" >"$file"
    echo "report=$file"
    printf '%s\n' "$usage"
    ;;
*)
    echo "usage: build-item.sh version | locate <item-id> | gates | cites [<commit>] | report <item-id>" >&2
    exit 2
    ;;
esac
