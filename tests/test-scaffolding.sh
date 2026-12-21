#!/bin/bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
unset DATABASE_URL DB_ENGINE DB_DSN UI_KIT UUID_ENABLED SPECIAL_ICON_ENABLED SELECTED_ICON_ENABLED IMPORT_ENABLED PEICHP_STAGING_DB
export LC_ALL=C
check() { if ! "$@"; then echo 'Test failed' >&2; exit 1; fi; }
read_config() {
    local app=$1
    (cd "$app" && php -r '$_SERVER["SCRIPT_URI"] = "http://localhost/index.php"; require "var/config.php"; echo json_encode([CAMILA_LANG,CAMILA_APPLICATION_UI_KIT,CAMILA_APPLICATION_UUID_ENABLED,CAMILA_WORKTABLE_SPECIAL_ICON_ENABLED,CAMILA_WORKTABLE_SELECTED_ICON_ENABLED,CAMILA_WORKTABLE_IMPORT_ENABLED,CAMILA_DB_DSN,CAMILA_AUTH_DSN]);')
}
assert_config() {
    local app=$1 locale=$2 flag=$3 expected_dsn=$4 actual
    actual=$(read_config "$app")
    EXPECTED_DSN="$expected_dsn" EXPECTED_LOCALE="$locale" EXPECTED_FLAG="$flag" ACTUAL="$actual" php -r '$f=getenv("EXPECTED_FLAG")==="true"; $d=getenv("EXPECTED_DSN"); $e=[getenv("EXPECTED_LOCALE"),"bulma",$f,$f,$f,$f,$d,$d]; if(json_decode(getenv("ACTUAL"),true)!==$e) exit(1);'
}
# realpath() yields the native separators PHP reports at runtime (backslashes on Windows).
sqlite_dsn() { php -r 'echo "sqlite3://".str_replace("+","%20",urlencode(realpath($argv[1]."/var")."/db/camila.db"));' "$1"; }
for lang in it en; do
    "$ROOT/install-camila-app.sh" "$TMP/base with spaces" "$lang" worktable "$lang"
    app="$TMP/base with spaces/app/$lang"
    assert_config "$app" "$lang" true "$(sqlite_dsn "$app")"
    check test -f "$app/var/db/.htaccess"
    check test -f "$app/var/tmp/.htaccess"
    check test -f "$app/images/favicon.ico"
    check test "$(find "$app" -maxdepth 1 -name 'cf_worktable[0-9]*.php' | wc -l)" -eq 99
    while IFS= read -r -d '' p; do php -l "$p" >/dev/null; done < <(find "$app" -name '*.php' -print0)
    if grep -qE '%%[A-Z_]+%%' "$app/var/"*.php; then exit 1; fi
    # Verify all unmodified files are byte-identical to the common scaffold.
    while IFS= read -r -d '' p; do
        rel=${p#"$ROOT/templates/scaffolding/worktable/"}
        case "$rel" in var/config.php|var/1270014001.inc.php|var/database-config.inc.php) continue;; esac
        cmp "$p" "$app/$rel"
    done < <(find "$ROOT/templates/scaffolding/worktable" -type f -print0)
done
UUID_ENABLED=false SPECIAL_ICON_ENABLED=false SELECTED_ICON_ENABLED=false IMPORT_ENABLED=false DB_ENGINE=sqlite "$ROOT/install-camila-app.sh" "$TMP" flags worktable-sqlite-it en
DATABASE_URL='postgres://user:pass@db.example/test' assert_config "$TMP/app/flags" en false "$(sqlite_dsn "$TMP/app/flags")"
# Preserve default automatic PostgreSQL selection, including port and encoding.
DATABASE_URL='postgres://user:p%40ss@db.example:5433/test?sslmode=require' assert_config "$TMP/base with spaces/app/it" it true 'postgres9://user:p%40ss@db.example:5433/test?sslmode=require'
DB_ENGINE=postgresql "$ROOT/install-camila-app.sh" "$TMP" pg worktable en
DATABASE_URL='postgresql://user:pass@db.example:5433/test' assert_config "$TMP/app/pg" en true 'postgres9://user:pass@db.example:5433/test'
# Explicit DSN must round-trip without shell, sed or PHP interpolation.
dsn="mysql://user:p'\\\$&@db.example/test?x=1&y=2"
DB_DSN="$dsn" "$ROOT/install-camila-app.sh" "$TMP" custom worktable en
assert_config "$TMP/app/custom" en true "$dsn"
# The builder always stages SQLite before activating the deployment profile.
PEICHP_STAGING_DB=1 DB_DSN="$dsn" "$ROOT/install-camila-app.sh" "$TMP" staged worktable en
DATABASE_URL='postgres://user:pass@db.example/test' assert_config "$TMP/app/staged" en true "$(sqlite_dsn "$TMP/app/staged")"
DB_DSN="$dsn" "$ROOT/render-camila-database.sh" "$TMP/app/staged"
assert_config "$TMP/app/staged" en true "$dsn"
# Invalid inputs and existing instances must fail closed.
expect_fail() { if "$@" >/dev/null 2>&1; then echo 'Unexpected success' >&2; exit 1; fi; }
expect_fail "$ROOT/install-camila-app.sh" "$TMP" staged worktable en
assert_config "$TMP/app/staged" en true "$dsn"
expect_fail "$ROOT/install-camila-app.sh" "$TMP" invalid worktable fr
expect_fail "$ROOT/install-camila-app.sh" "$TMP" ../escape worktable en
expect_fail env UI_KIT=bootstrap3 "$ROOT/install-camila-app.sh" "$TMP" invalid worktable en
expect_fail env UUID_ENABLED=invalid "$ROOT/install-camila-app.sh" "$TMP" invalid worktable en
expect_fail env DB_ENGINE=grugletdb DB_DSN="$dsn" "$ROOT/install-camila-app.sh" "$TMP" invalid worktable en
expect_fail env DB_ENGINE=sqlite DB_DSN="$dsn" "$ROOT/install-camila-app.sh" "$TMP" invalid worktable en
expect_fail env DB_ENGINE=custom "$ROOT/install-camila-app.sh" "$TMP" invalid worktable en
check test ! -e "$TMP/app/invalid"
# GrugletDB: used in place also while staging, API through ADOdb. Empty stubs stand
# in for ADOdb and the driver, which the profile loads from vendor/.
mkdir -p "$TMP/gr/vendor/adodb/adodb-php" "$TMP/gr/vendor/linkingtechnologies/grugletdb/drivers/adodb"
echo '<?php' > "$TMP/gr/vendor/adodb/adodb-php/adodb.inc.php"
echo '<?php' > "$TMP/gr/vendor/linkingtechnologies/grugletdb/drivers/adodb/register.php"
PEICHP_STAGING_DB=1 DB_ENGINE=grugletdb "$ROOT/install-camila-app.sh" "$TMP/gr" demo worktable en
app="$TMP/gr/app/demo"
gdsn=$(php -r 'echo "grugletdb://".str_replace("+","%20",urlencode(realpath($argv[1]."/var")."/db/grugletdb"));' "$app")
assert_config "$app" en true "$gdsn"
check test "$(cd "$app" && php -r '$_SERVER["SCRIPT_URI"]="http://localhost/index.php"; require "var/config.php"; var_export(CAMILA_API_DB_ADODB);')" = true
for f in "$ROOT/"*.sh; do bash -n "$f"; done
printf 'PASS: scaffold, locale, defaults, flags, database profiles, staging, assets, PHP/Bash syntax and invalid inputs.\n'
