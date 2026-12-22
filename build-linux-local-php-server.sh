#!/bin/bash

set -euo pipefail

# Check if an existing compiled binary matches the expected version.
# Arguments:
#   $1: full path to the binary (e.g. /path/to/bin/php)
#   $2: expected version string (e.g. 8.3.3 or 1.27.0)
check_existing_build() {
	local CMD="$1"
	local EXPECTED_VERSION="$2"

	echo ">>> [DEBUG] check_existing_build()"
	echo ">>> [DEBUG] Binary path: $CMD"
	echo ">>> [DEBUG] Expected version: $EXPECTED_VERSION"

	# If the binary does not exist or is not executable, treat as no build
	if [ ! -x "$CMD" ]; then
		echo ">>> [DEBUG] Binary does not exist or is not executable."
		return 1
	fi

	echo ">>> [DEBUG] Running: $CMD -v"
	local RAW_OUTPUT
	RAW_OUTPUT="$("$CMD" -v 2>&1)"
	echo ">>> [DEBUG] Raw version output:"
	echo "$RAW_OUTPUT"

	# Extract version number from `<cmd> -v` output
	local INSTALLED_VERSION
	INSTALLED_VERSION="$(echo "$RAW_OUTPUT" | head -n1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')" || true

	echo ">>> [DEBUG] Extracted INSTALLED_VERSION: '${INSTALLED_VERSION}'"

	if [ -z "$INSTALLED_VERSION" ]; then
		echo ">>> [DEBUG] No version number extracted → build not reusable"
		return 1
	fi

	if [ "$INSTALLED_VERSION" = "$EXPECTED_VERSION" ]; then
		echo ">>> [DEBUG] Version MATCHES. Reusing build."
		return 0
	else
		echo ">>> [DEBUG] Version MISMATCH."
		echo ">>> [DEBUG] Installed: $INSTALLED_VERSION"
		echo ">>> [DEBUG] Expected:   $EXPECTED_VERSION"
		return 1
	fi
}

# Translate the ext-* requirements of composer.json into ./configure options and
# development packages. An extension without a rule here stops the build.
resolve_php_extensions() {
	local COMPOSER_JSON="$1"
	# Always needed: build tools, PHP's default XML and SQLite support, zlib.
	PHP_PACKAGES=(build-essential pkg-config autoconf bison re2c libxml2-dev libsqlite3-dev zlib1g-dev)
	PHP_CONFIGURE_EXT=(--with-zlib)
	PHP_EXTENSIONS="$(jq -r '.require | keys[] | select(startswith("ext-")) | ltrimstr("ext-")' "$COMPOSER_JSON")"
	if [ -z "$PHP_EXTENSIONS" ]; then
		echo "Error: no PHP extensions found in $COMPOSER_JSON" >&2
		exit 1
	fi

	local EXT
	for EXT in $PHP_EXTENSIONS; do
		case "$EXT" in
			curl) PHP_CONFIGURE_EXT+=(--with-curl); PHP_PACKAGES+=(libcurl4-openssl-dev) ;;
			exif) PHP_CONFIGURE_EXT+=(--enable-exif) ;;
			fileinfo) ;; # enabled by default
			gd) PHP_CONFIGURE_EXT+=(--enable-gd --with-jpeg --with-freetype); PHP_PACKAGES+=(libpng-dev libjpeg-dev libfreetype6-dev) ;;
			mbstring) PHP_CONFIGURE_EXT+=(--enable-mbstring); PHP_PACKAGES+=(libonig-dev) ;;
			mysqli) PHP_CONFIGURE_EXT+=(--with-mysqli) ;;
			openssl) PHP_CONFIGURE_EXT+=(--with-openssl); PHP_PACKAGES+=(libssl-dev) ;;
			pdo_mysql) PHP_CONFIGURE_EXT+=(--with-pdo-mysql) ;;
			pdo_sqlite) PHP_CONFIGURE_EXT+=(--with-pdo-sqlite) ;;
			sqlite3) PHP_CONFIGURE_EXT+=(--with-sqlite3) ;;
			xsl) PHP_CONFIGURE_EXT+=(--with-xsl); PHP_PACKAGES+=(libxslt-dev) ;;
			zip) PHP_CONFIGURE_EXT+=(--with-zip); PHP_PACKAGES+=(libzip-dev) ;;
			*)
				echo "Error: composer.json requires ext-$EXT: add a rule for it in resolve_php_extensions()" >&2
				exit 1
				;;
		esac
	done
}

# Fail if the binary (also a reused one) lacks a required extension.
check_php_extensions() {
	local MODULES EXT MISSING=""
	MODULES="$("$1" -n -m)"
	for EXT in $PHP_EXTENSIONS; do
		grep -qix "$EXT" <<<"$MODULES" || MISSING="$MISSING $EXT"
	done
	if [ -n "$MISSING" ]; then
		echo "Error: PHP lacks these extensions required by composer.json:$MISSING" >&2
		echo "Delete the build directory to recompile." >&2
		exit 1
	fi
	echo ">>> All extensions required by composer.json are present."
}

build_php_from_source() {
	local PHP_VERSION="$1"
	local PREFIX="$2"
	local PHP_BIN="$PREFIX/bin/php"

	# If PHP binary already exists and version matches, reuse it
	if check_existing_build "$PHP_BIN" "$PHP_VERSION"; then
		echo ">>> PHP $PHP_VERSION already built at $PHP_BIN. Reusing existing build."
		return 0
	fi

	echo ">>> Building PHP $PHP_VERSION into: $PREFIX"

	# Ensure prefix exists
	mkdir -p "$PREFIX"

	# Install build dependencies (Ubuntu/Debian)
	if command -v apt-get >/dev/null 2>&1; then
		echo ">>> Installing PHP build dependencies via apt-get..."
		local SUDO=""
		if command -v sudo >/dev/null 2>&1 && [ "$EUID" -ne 0 ]; then
			SUDO="sudo"
		fi

		$SUDO apt-get update
		$SUDO apt-get install -y "${PHP_PACKAGES[@]}"
	else
		echo "Warning: apt-get not found. Make sure all build deps are installed manually."
	fi

	# Temporary build directory
	local WORKDIR
	WORKDIR="$(mktemp -d)"
	echo ">>> Using temporary directory: $WORKDIR"

	pushd "$WORKDIR" >/dev/null

	echo ">>> Downloading PHP sources..."
	wget "https://www.php.net/distributions/php-$PHP_VERSION.tar.xz" -O "php-$PHP_VERSION.tar.xz" ||
		{
			echo "Error downloading PHP sources"
			exit 1
		}

	echo ">>> Extracting PHP sources..."
	tar xf "php-$PHP_VERSION.tar.xz"
	cd "php-$PHP_VERSION"

	export CFLAGS="-Os -fdata-sections -ffunction-sections"
	export LDFLAGS="-Wl,--gc-sections"

	echo ">>> Configuring PHP..."
	./configure \
		--prefix="$PREFIX" \
		--enable-cli \
		--enable-fpm \
		--disable-cgi \
		"${PHP_CONFIGURE_EXT[@]}"

	echo ">>> Building PHP..."
	local JOBS=1
	if command -v nproc >/dev/null 2>&1; then
		JOBS="$(nproc)"
	fi
	make -j"$JOBS"

	echo ">>> Installing PHP..."
	make install

	if command -v strip >/dev/null 2>&1; then
		echo ">>> Stripping PHP binary to reduce size..."
		strip "$PREFIX/bin/php" || true
		[ -f "$PREFIX/sbin/php-fpm" ] && strip "$PREFIX/sbin/php-fpm" || true
	fi

	echo ">>> Removing dev files (headers, static libs) from PHP prefix..."
	rm -rf "$PREFIX/include" || true
	find "$PREFIX/lib" -name '*.a' -delete || true

	echo ">>> Copying php.ini-production to prefix..."
	cp php.ini-production "$PREFIX/php.ini"

	# Detect and set extension_dir to the compiled extension directory
	if [ -d "$PREFIX/lib/php/extensions" ]; then
		local EXT_DIR
		EXT_DIR="$(find "$PREFIX/lib/php/extensions" -maxdepth 1 -mindepth 1 -type d | head -n1 || true)"
		if [ -n "$EXT_DIR" ]; then
			echo ">>> Setting extension_dir to: $EXT_DIR"
			sed -i "s@;extension_dir = .*@extension_dir = \"$EXT_DIR\"@g" "$PREFIX/php.ini" || true
		fi
	fi

	popd >/dev/null
	rm -rf "$WORKDIR"

	echo ">>> PHP $PHP_VERSION build completed."
}

build_nginx_from_source() {
	local NGINX_VERSION="$1"
	local PREFIX="$2"
	local NGINX_BIN="$PREFIX/sbin/nginx"

	# If Nginx binary already exists and version matches, reuse it
	if check_existing_build "$NGINX_BIN" "$NGINX_VERSION"; then
		echo ">>> Nginx $NGINX_VERSION already built at $NGINX_BIN. Reusing existing build."
		return 0
	fi

	echo ">>> Building Nginx $NGINX_VERSION into: $PREFIX"

	# Ensure prefix exists
	mkdir -p "$PREFIX"

	# Install build dependencies (Ubuntu/Debian)
	if command -v apt-get >/dev/null 2>&1; then
		echo ">>> Installing Nginx build dependencies via apt-get..."
		local SUDO=""
		if command -v sudo >/dev/null 2>&1 && [ "$EUID" -ne 0 ]; then
			SUDO="sudo"
		fi

		$SUDO apt-get update
		$SUDO apt-get install -y \
			build-essential \
			libpcre3-dev \
			zlib1g-dev \
			libssl-dev
	else
		echo "Warning: apt-get not found. Make sure Nginx build deps are installed manually."
	fi

	# Temporary build directory
	local WORKDIR
	WORKDIR="$(mktemp -d)"
	echo ">>> Using temporary directory for Nginx: $WORKDIR"

	pushd "$WORKDIR" >/dev/null

	local TARBALL="nginx-${NGINX_VERSION}.tar.gz"
	local URL="https://nginx.org/download/${TARBALL}"

	echo ">>> Downloading Nginx sources from: $URL"
	wget -O "$TARBALL" "$URL" ||
		{
			echo "Error downloading Nginx sources"
			exit 1
		}

	echo ">>> Extracting Nginx sources..."
	tar xzf "$TARBALL"

	cd "nginx-${NGINX_VERSION}"

	echo ">>> Configuring Nginx..."
	./configure \
		--prefix="$PREFIX" \
		--with-http_ssl_module \
		--with-http_gzip_static_module \
		--with-http_stub_status_module

	echo ">>> Building Nginx..."
	local JOBS=1
	if command -v nproc >/dev/null 2>&1; then
		JOBS="$(nproc)"
	fi
	make -j"$JOBS"

	echo ">>> Installing Nginx..."
	make install

	if command -v strip >/dev/null 2>&1; then
		echo ">>> Stripping Nginx binary to reduce size..."
		strip "$PREFIX/sbin/nginx" || true
	fi

	rm -rf "$PREFIX/include" 2>/dev/null || true

	popd >/dev/null
	rm -rf "$WORKDIR"

	echo ">>> Nginx $NGINX_VERSION build completed."
}

# Copy the shared libraries the binaries need next to them, so the package runs
# on a machine without the development packages. glibc stays out: the target
# must provide one at least as recent as the build machine's.
bundle_shared_libs() {
	local DEST="$1"
	shift
	mkdir -p "$DEST"
	local BIN LIB
	for BIN in "$@"; do
		[ -x "$BIN" ] || continue
		while read -r LIB; do
			case "$(basename "$LIB")" in
				libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*|libresolv.so.*|ld-linux*) continue ;;
			esac
			cp -L "$LIB" "$DEST/"
		done < <(ldd "$BIN" | awk '$2 == "=>" && $3 ~ /^\// { print $3 }')
	done
	echo ">>> Bundled $(find "$DEST" -type f | wc -l) shared libraries into $DEST"
}

# Check if required commands are installed
REQUIRED_COMMANDS=("wget" "unzip" "sed" "jq")
for cmd in "${REQUIRED_COMMANDS[@]}"; do
	if ! command -v "$cmd" &>/dev/null; then
		echo "Error: Required command '$cmd' is not installed."
		echo "If you are using WSL (Ubuntu/Debian), install it by running:"
		echo "  sudo apt update && sudo apt install -y $cmd"
		exit 1
	fi
done

# Check if PHP version is provided
if [ -z "${1:-}" ]; then
	echo "Usage: $0 <php_version> [lang] [nginx_version]"
	exit 1
fi

PHP_VERSION="$1"
LANGUAGE="${2:-"en"}"
NGINX_VERSION="${3:-}"

# Resolve script directory (so paths are absolute and robust)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Path to the composer.json file
COMPOSER_JSON="$SCRIPT_DIR/temp/composer.json"

# URL of the composer.json file
COMPOSER_URL="https://raw.githubusercontent.com/linkingtechnologies/camila-php-framework/master/composer.json"

# Remove the build directory if it exists (only if KEEP_BUILD_DIR is not set)
# Note: if you want to reuse compiled binaries across runs, set KEEP_BUILD_DIR.
if [ -z "${KEEP_BUILD_DIR:-}" ]; then
	rm -rf "$SCRIPT_DIR/build"
else
	echo "Skipping build directory removal because KEEP_BUILD_DIR is set"
fi

mkdir -p "$SCRIPT_DIR/temp"

# Download the composer.json file using wget
wget -q -O "${COMPOSER_JSON}" "$COMPOSER_URL"
resolve_php_extensions "$COMPOSER_JSON"

if [ -z "$NGINX_VERSION" ]; then
	echo "Using PHP built-in server. Skipping Nginx build."
	mkdir -p "$SCRIPT_DIR/build/php"
else
	echo "Building Nginx version $NGINX_VERSION from source..."
	NGINX_PREFIX="$SCRIPT_DIR/build/nginx"

	# Build Nginx into build/nginx (with reuse if already built)
	build_nginx_from_source "$NGINX_VERSION" "$NGINX_PREFIX"

	# Create folders used by the templates
	mkdir -p "$NGINX_PREFIX/php"
	mkdir -p "$NGINX_PREFIX/temp"
	touch "$NGINX_PREFIX/temp/.gitkeep"
fi

echo "Checking PHP version $PHP_VERSION"

if [ -z "$NGINX_VERSION" ]; then
	# PHP-only mode: install into build/php
	PHP_PREFIX="$SCRIPT_DIR/build/php"
else
	# Nginx+PHP mode: install PHP into build/nginx/php
	PHP_PREFIX="$SCRIPT_DIR/build/nginx/php"
fi

# Build PHP into the chosen prefix (with reuse if already built)
build_php_from_source "$PHP_VERSION" "$PHP_PREFIX"
check_php_extensions "$PHP_PREFIX/bin/php"

# Path to php.ini in our local PHP build
PHP_INI="$PHP_PREFIX/php.ini"

# -----------------------------------------
# Apply the templates of this checkout
# -----------------------------------------
if [ -z "$NGINX_VERSION" ]; then
	echo "[Embedded PHP]"
	cp -rf "$SCRIPT_DIR/templates/linux/embedded/"* "$SCRIPT_DIR/build/"
	LIB_DIR="$SCRIPT_DIR/build/lib"
else
	echo "[Nginx+PHP]"
	cp -rf "$SCRIPT_DIR/templates/linux/nginx/"* "$SCRIPT_DIR/build/"
	LIB_DIR="$SCRIPT_DIR/build/nginx/lib"
fi

bundle_shared_libs "$LIB_DIR" "$PHP_PREFIX/bin/php" "$PHP_PREFIX/sbin/php-fpm" "$SCRIPT_DIR/build/nginx/sbin/nginx"

rm -f "$SCRIPT_DIR/build/nginx/html/index.html" 2>/dev/null || true

echo "Applying php.ini tweaks..."

sed -i 's/error_reporting = E_ALL \& ~E_DEPRECATED \& ~E_STRICT/error_reporting = E_ALL \& ~E_DEPRECATED \& ~E_STRICT \& ~E_NOTICE \& ~E_WARNING/g' "$PHP_INI" || true
sed -i 's/display_errors = Off/display_errors = On/g' "$PHP_INI" || true
sed -i 's/max_execution_time = 30/max_execution_time = 900/g' "$PHP_INI" || true
sed -i 's/max_input_vars = 1000/max_input_vars = 100000/g' "$PHP_INI" || true
sed -i 's/upload_max_filesize = 2M/upload_max_filesize = 10M/g' "$PHP_INI" || true
sed -i 's/;date.timezone =/date.timezone = "Europe\/London"/g' "$PHP_INI" || true
sed -i 's/memory_limit = 128M/memory_limit = 256M/g' "$PHP_INI" || true

if [ "$LANGUAGE" == "it" ]; then
	if [ -f "$SCRIPT_DIR/build/view_IP_addresses.sh" ]; then
		mv "$SCRIPT_DIR/build/view_IP_addresses.sh" "$SCRIPT_DIR/build/mostra_indirizzi_IP.sh"
	fi
	if [ -f "$SCRIPT_DIR/build/start_server.sh" ]; then
		mv "$SCRIPT_DIR/build/start_server.sh" "$SCRIPT_DIR/build/avvia_server.sh"
	fi
	if [ -f "$SCRIPT_DIR/build/start_server_8080.sh" ]; then
		mv "$SCRIPT_DIR/build/start_server_8080.sh" "$SCRIPT_DIR/build/avvia_server_8080.sh"
	fi
	if [ -f "$SCRIPT_DIR/build/stop_server.sh" ]; then
		mv "$SCRIPT_DIR/build/stop_server.sh" "$SCRIPT_DIR/build/ferma_server.sh"
	fi
	echo "Batch files have been renamed to Italian (if they exist)."
fi

echo "Script completed successfully."
