#!/bin/bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $# -ge 4 && $# -le 5 ]] || fail 'Usage: install-camila-app.sh <camila_base_dir> <appdir> <template> <locale> [local]'
CAMILA_BASE_DIR=$1
APPDIR=$2
TEMPLATE=$3
LOCALE=$4
TRANSFER_MODE=${5:-local}
[[ "$APPDIR" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]] || fail 'Invalid application directory name.'
[[ "$LOCALE" == it || "$LOCALE" == en ]] || fail 'Locale must be it or en.'
[[ "$TRANSFER_MODE" == local ]] || fail 'Only local transfer is supported.'
case "$TEMPLATE" in
    worktable|worktable-sqlite-it|worktable-sqlite-en) ;;
    *) fail 'Unsupported scaffold. Use worktable.' ;;
esac
for flag in UUID_ENABLED SPECIAL_ICON_ENABLED SELECTED_ICON_ENABLED IMPORT_ENABLED; do
    value=${!flag-true}
    [[ "$value" == true || "$value" == false ]] || fail "$flag must be true or false."
    printf -v "$flag" '%s' "$value"
done
[[ ${UI_KIT-bulma} == bulma ]] || fail 'Only Bulma is supported.'
"$SCRIPT_DIR/render-camila-database.sh" --validate
DESTINATION="$CAMILA_BASE_DIR/app/$APPDIR"
mkdir -p -- "$CAMILA_BASE_DIR/app"
# Never overwrite an installed application's configuration or data.
[[ ! -e "$DESTINATION" && ! -L "$DESTINATION" ]] || fail 'Application destination already exists; use a fresh build directory.'
stage=$(mktemp -d "$CAMILA_BASE_DIR/app/.worktable.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
cp -a "$SCRIPT_DIR/templates/scaffolding/worktable/." "$stage/"
sed -i "s/%%LOCALE%%/$LOCALE/g" "$stage/var/config.php"
for flag in UUID_ENABLED SPECIAL_ICON_ENABLED SELECTED_ICON_ENABLED IMPORT_ENABLED; do
    sed -i "s/%%${flag}%%/${!flag}/g" "$stage/var/1270014001.inc.php"
done
if [[ ${PEICHP_STAGING_DB:-0} == 1 ]]; then
    "$SCRIPT_DIR/render-camila-database.sh" "$stage" --staging
else
    "$SCRIPT_DIR/render-camila-database.sh" "$stage"
fi
if grep -qE '%%[A-Z_]+%%' "$stage/var/config.php" "$stage/var/1270014001.inc.php" "$stage/var/database-config.inc.php"; then
    fail 'Unresolved scaffold placeholder.'
fi
chmod 0755 "$stage"
mv -T -- "$stage" "$DESTINATION"
echo "WorkTable scaffold deployed locally: $DESTINATION"
