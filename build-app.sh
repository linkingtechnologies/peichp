#!/bin/bash
# Build an application described by a profile, normally kept in the repository of its
# plugin (.peichp/app.env). Give the profile file, or the plugin name: the profile then
# comes from the plugin cloned next to peichp or, without a clone, from its main branch
# on GitHub. The profile is a shell fragment that sets APP_ID,
# LOCALE, APP_NAME, APP_TITLE, APP_GROUP and, optionally, PLUGIN_NAMES
# (comma-separated) and REMOTE_DB_DSN (database of the remote build type).
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }

[[ $# == 2 ]] || fail 'Usage: build-app.sh <profile_file|plugin_name> <build_type>'

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
profile=$1
if [[ ! -f "$profile" && "$profile" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]]; then
	repo=camila-php-framework-app-plugin-$profile
	if [[ -f "$SCRIPT_DIR/../$repo/.peichp/app.env" ]]; then
		profile="$SCRIPT_DIR/../$repo/.peichp/app.env"
	else
		mkdir -p "$SCRIPT_DIR/temp"
		profile="$SCRIPT_DIR/temp/$1.app.env"
		wget -q -O "$profile" "https://raw.githubusercontent.com/linkingtechnologies/$repo/main/.peichp/app.env" ||
			fail "No .peichp/app.env found for plugin $1"
	fi
fi
[[ -f "$profile" ]] || fail "Profile not found: $1"
echo "Profile: $profile"

unset APP_ID LOCALE APP_NAME APP_TITLE APP_GROUP PLUGIN_NAMES REMOTE_DB_DSN
# A profile checked out on Windows may have CRLF line endings.
source <(tr -d '\r' < "$profile")
for name in APP_ID LOCALE APP_NAME APP_TITLE APP_GROUP; do
	[[ -n "${!name:-}" ]] || fail "$name is missing in $profile"
done

# DB_DSN from the environment wins over the profile. An explicit DB_ENGINE (for example
# sqlite) also sets aside the database of the profile.
dsn=""
if [[ $2 == remote ]]; then
	dsn=${DB_DSN:-}
	if [[ -z "$dsn" && -z "${DB_ENGINE:-}" ]]; then dsn=${REMOTE_DB_DSN:-}; fi
fi

cd "$SCRIPT_DIR"
exec ./build-worktable-app.sh "$2" "$APP_ID" "$LOCALE" "$APP_NAME" "$APP_TITLE" "$APP_GROUP" "${PLUGIN_NAMES:-}" "$dsn"
