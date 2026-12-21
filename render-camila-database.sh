#!/bin/bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

fail() { printf '%s\n' "$*" >&2; exit 1; }

# Validate without writing any files, before the build downloads a runtime.
resolve_profile() {
    local engine=${DB_ENGINE:-} dsn=${DB_DSN:-}
    if [[ -z "$engine" ]]; then
        if [[ -n "$dsn" ]]; then engine=custom; else engine=auto; fi
    fi
    case "$engine" in
        auto|sqlite) [[ -z "$dsn" ]] || fail 'DB_DSN conflicts with DB_ENGINE=auto/sqlite; use custom.' ;;
        postgresql)
            if [[ -n "$dsn" ]]; then
                [[ "$dsn" == postgres9://* ]] || fail 'PostgreSQL DB_DSN must use postgres9://.'
                engine=custom
            fi ;;
        custom) [[ "$dsn" =~ ^[a-zA-Z][a-zA-Z0-9_]*://.+$ ]] || fail 'Custom DB_DSN must be a nonempty ADOdb DSN.' ;;
        grugletdb) [[ -z "$dsn" ]] || fail 'DB_DSN conflicts with DB_ENGINE=grugletdb.' ;;
        *) fail 'Unsupported DB_ENGINE. Use sqlite, postgresql, grugletdb, auto or custom.' ;;
    esac
    printf '%s\n' "$engine"
}

profile=$(resolve_profile)
if [[ ${1:-} == --validate && $# == 1 ]]; then exit 0; fi
[[ $# == 1 || $# == 2 ]] || fail 'Usage: render-camila-database.sh <app_directory> [--staging]'
app=$1
if [[ $# == 2 ]]; then
    [[ $2 == --staging ]] || fail 'Invalid rendering mode.'
    # No external server is involved: GrugletDB is initialized in place.
    [[ "$profile" == grugletdb ]] || profile=sqlite
fi
[[ -d "$app/var" ]] || fail 'Application var directory does not exist.'
target="$app/var/database-config.inc.php"
tmp=$(mktemp "$app/var/.database-config.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
# Render the complete database fragment from the single scaffold placeholder.
{
    sed '/^%%DATABASE_CONFIG%%$/,$d' "$SCRIPT_DIR/templates/scaffolding/worktable/var/database-config.inc.php"
    case "$profile" in
        auto)
            printf 'if (getenv("DATABASE_URL") !== false && getenv("DATABASE_URL") !== "") {\n'
            cat "$SCRIPT_DIR/templates/database/postgresql.php"
            printf '} else {\n'
            cat "$SCRIPT_DIR/templates/database/sqlite.php"
            printf '}\n' ;;
        custom)
            # Kept readable so it can be edited on the server. Escape it for a PHP
            # single-quoted string; the quoted replacement keeps & and \ literal.
            escaped=$(printf '%s' "$DB_DSN" | sed -e 's/\\/\\\\/g' -e "s/'/\\\\'/g")
            fragment=$(<"$SCRIPT_DIR/templates/database/custom.php")
            printf '%s\n' "${fragment//'%%DB_DSN%%'/"$escaped"}" ;;
        *) cat "$SCRIPT_DIR/templates/database/$profile.php" ;;
    esac
} > "$tmp"
# Preserve readable config permissions for portable PHP runtimes; var must
# not be web-accessible. Never log the rendered DSN.
chmod 0644 "$tmp"
if grep -qE '%%[A-Z_]+%%' "$tmp"; then fail 'Unresolved database placeholder.'; fi
mv -f -- "$tmp" "$target"
