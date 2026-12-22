# README.md

# PHP Environment Setup Scripts

This repository contains multiple Bash scripts that automate the creation, configuration, and packaging of **local environments for running PHP applications**, as well as building applications based on the **Camila PHP Framework**:

**https://github.com/linkingtechnologies/camila-php-framework**

For the Camila PHP Framework, this repository is the application builder and
packager. It prepares a PHP runtime, downloads the framework, creates a
WorkTable application from the bundled scaffold, installs and initializes its
plugins, configures the database, and packages the result for Windows, Linux,
Docker or a remote server. The framework and the plugins live in their own
repositories and are downloaded at build time.

Some scripts target Windows (using downloadable PHP builds and optional Nginx), others build self-contained environments on Linux by compiling components from source, and one orchestrates the full build of the WorkTable application.

While examples often reference WSL (Windows Subsystem for Linux), any modern Linux environment can run these scripts.

---

## Table of Contents

1. [Scripts Index](#scripts-index)  
2. [Script: build-win-local-php-server.sh](#script-build-win-local-php-serversh)  
3. [Script: build-linux-local-php-server.sh](#script-build-linux-local-php-serversh)  
4. [Script: build-worktable-app.sh](#script-build-worktable-appsh)  
5. [Example: Downloading and Running a Local PHP Server](#example-downloading-and-running-a-local-php-server)  
6. [Notes](#notes)  
7. [Troubleshooting](#troubleshooting)

---

## Scripts Index

- **build-win-local-php-server.sh**  
  Creates a portable PHP environment for Windows, with optional Nginx.

- **build-linux-local-php-server.sh**  
  Builds a portable PHP environment for Linux by compiling PHP and optionally Nginx from source.

- **build-worktable-app.sh**  
  Builds the WorkTable application, orchestrating the complete Camila-based build pipeline.

### Application builds

`build-app.sh <profile_file|plugin_name> <build_type>` builds an application from a profile
kept in the repository of its plugin, so peichp holds nothing specific to one
application. With a plugin name, the profile is `.peichp/app.env` of the plugin
cloned next to peichp or, without a clone, of its `main` branch on GitHub:

```bash
./build-app.sh segreteria-campo win-local-nginx
```

These shortcuts do the same:

| Script | Plugin | Build type |
| --- | --- | --- |
| `build-win-segreteria-campo.sh` | `segreteria-campo` | `win-local-nginx` |
| `build-linux-segreteria-campo.sh` | `segreteria-campo` | `linux-local-nginx` |
| `build-docker-segreteria-campo-it.sh` | `segreteria-campo` | `docker-nginx` |
| `build-remote-segreteria-campo.sh` | `segreteria-campo` | `remote` |
| `build-win-grugletdb-segreteria-campo.sh` | `segreteria-campo` | `win-local-nginx`, GrugletDB |
| `build-linux-grugletdb-segreteria-campo.sh` | `segreteria-campo` | `linux-local-nginx`, GrugletDB |
| `build-win-preaccreditamenti.sh` | `preaccreditamenti` | `win-local-nginx` |
| `build-remote-preaccreditamenti.sh` | `preaccreditamenti` | `remote` |

A profile is a shell fragment (it is executed: use only trusted files):

```bash
APP_ID=myapp
LOCALE=it
APP_NAME="My application"
APP_TITLE="My application"
APP_GROUP="My group"
PLUGIN_NAMES="worktable,my-plugin"
REMOTE_DB_DSN=mysql://user:password@host:port/database   # only for the remote build type
```

`DB_ENGINE` and `DB_DSN` are read from the environment, as with
`build-worktable-app.sh`. Keep real credentials out of the profile and out of Git.

`build-worktable-en.sh` and `build-docker-worktable-en.sh` build the plain
WorkTable application, without a profile.

### Helper scripts

Used by `build-worktable-app.sh`:

- `install-camila-framework.sh`, `install-camila-app.sh`,
  `install-camila-app-plugin.sh`: copy the framework, the scaffold and the plugins.
- `init-camila-app.sh`, `init-camila-app-plugin.sh`: initialize them.
- `set-camila-app-config-var.sh`, `render-camila-database.sh`: write the
  application and database configuration.
- `php-cleanup.sh`: removes unneeded files from the PHP distribution.

---

## Script: build-win-local-php-server.sh

### Purpose  
Builds a self-contained PHP server environment for Windows, using either the PHP built-in server or an Nginx + PHP setup.  
The script downloads PHP (Windows binaries), optionally downloads Nginx (Windows binaries), applies templates, and configures `php.ini` and helper scripts.

### Usage
```bash
./build-win-local-php-server.sh <php_version> [lang] [nginx_version]
```

### Arguments
- **php_version** (required)  
  PHP version to download, e.g. `8.3.37`.

- **lang** (optional, default: `en`)  
  Supported: `en`, `it`.

- **nginx_version** (optional)  
  If omitted: PHP-only mode.  
  If provided: downloads and configures an Nginx + PHP environment.

---

## Script: build-linux-local-php-server.sh

### Purpose  
Builds a self-contained PHP server environment for Linux, using either the PHP built-in server or an Nginx + PHP-FPM setup.  
Unlike the Windows version, Linux builds compile PHP and optionally Nginx from source.

### Usage
```bash
./build-linux-local-php-server.sh <php_version> [lang] [nginx_version]
```

### Arguments
- **php_version** (required)  
  PHP version to compile, e.g. `8.3.37`.

- **lang** (optional, default: `en`)  
  Supported: `en`, `it`.

- **nginx_version** (optional)  
  If omitted: PHP-only mode.  
  If provided: compile and configure Nginx + PHP-FPM.

---

## Linux package

A `linux-local-nginx` package runs from any folder on
x86-64 Linux with a glibc at least as recent as the build machine's:

```bash
mkdir <app_id>
tar -xzf <app_id>-linux-local-nginx-*.tar.gz -C <app_id>
cd <app_id>
./start_server_8080.sh   # avvia_server_8080.sh with locale it
```

Run it as a normal user, not with `sudo`, so the application can write its data.
The package ships its own shared libraries, including OpenSSL and libcurl: they
get security updates only when the package is rebuilt.

The workflow of the
[segreteria-campo plugin](https://github.com/linkingtechnologies/camila-php-framework-app-plugin-segreteria-campo)
builds and tests it in GitHub Actions, on Debian 12.

---

## Docker image from a Linux package

`templates/docker/Dockerfile` makes an image of a `linux-local-nginx` package
without compiling again; its first lines show the commands. Only `app/<id>/var`
is a volume, so updating the image updates the code and keeps the data.

---

## Script: build-worktable-app.sh

### Purpose  
Builds the WorkTable application based on the **Camila PHP Framework**.  
The script performs the entire build workflow: validates commands, prepares server, installs framework, copies the bundled WorkTable scaffold, installs/init plugins, sets config vars, packages output.

### Usage
```bash
./build-worktable-app.sh [BUILD_TYPE] [APP_ID] [LOCALE] [APP_NAME] [APP_TITLE] [APP_GROUP] [PLUGIN_NAMES] [DB_DSN]
```

### Arguments (summary)

- **BUILD_TYPE**: `win-local-php`, `win-local-nginx` (default), `linux-local-php`, `linux-local-nginx`, `remote`, `docker-nginx`
- **APP_ID**: default `worktable`
- **LOCALE**: `en`, `it`
- **APP_NAME**
- **APP_TITLE**
- **APP_GROUP**
- **PLUGIN_NAMES**: comma-separated plugin names  
  Example:  
  For repo `camila-php-framework-app-plugin-example`, plugin name is:  
  `example`
- **DB_DSN**: optional explicit ADOdb deployment DSN (same for application and authentication).

### Unified WorkTable scaffold

The single scaffold is now bundled under `templates/scaffolding/worktable/`.
No external WorkTable template repository is downloaded. `install-camila-app.sh`
accepts `worktable` and the old `worktable-sqlite-it` / `worktable-sqlite-en`
names as aliases; the explicit locale selects the language. Existing destination
applications are not overwritten. Dotfiles and binary assets are copied intact.

The `%%...%%` placeholders are resolved in generated configuration files, not in
all application source files. Bulma is fixed. The following environment flags
are independent of the language, accept only `true` or `false`, and default to
`true`: `UUID_ENABLED`, `SPECIAL_ICON_ENABLED`, `SELECTED_ICON_ENABLED`,
`IMPORT_ENABLED`. The default locale of the main builder remains `en`.

Examples (existing positional arguments remain unchanged):

```bash
./build-worktable-app.sh linux-local-nginx worktable it
UUID_ENABLED=false ./build-worktable-app.sh linux-local-nginx worktable en
DB_ENGINE=sqlite ./build-worktable-app.sh docker-nginx worktable en
DB_ENGINE=postgresql ./build-worktable-app.sh remote worktable en
```

Database profiles are stored under `templates/database/` and rendered into
`var/database-config.inc.php`. SQLite uses a runtime-relative path. With no
`DB_ENGINE` and no `DB_DSN`, the default is SQLite, preserving the historic
`DATABASE_URL` PostgreSQL override (`auto`). Explicit `DB_ENGINE=sqlite`
ignores that environment variable. `DB_ENGINE=postgresql` uses a runtime
`DATABASE_URL` (or an explicit `postgres9://` DSN); `DB_ENGINE=custom` uses the
supplied `DB_DSN`. A nonempty legacy DSN selects `custom` automatically. The
positional DSN takes precedence over the environment variable when supplied.
Keep credentials out of Git and logs. The explicit DSN is written in **plain
text** to `app/<id>/var/database-config.inc.php`, where it can be edited. Protect the entire `app/<id>/var/`
from web access and restrict filesystem access to the application runtime.

For safety and compatibility with existing remote packaging, all app/plugin
initialization during the build uses a freshly staged SQLite database, even if
`DATABASE_URL` is present. The final deployment profile is activated after
initialization. Packaging does not initialize or reset an external database.
External database schema setup is a separate deployment operation; use a new,
empty authorized database. The legacy remote install flow is unchanged (do not
expose its installer publicly).

#### GrugletDB (experimental)

[GrugletDB](https://github.com/linkingtechnologies/grugletdb) is an embedded
database in alpha: **use synthetic data only**, never real personal data.

```bash
./build-win-grugletdb-segreteria-campo.sh
./build-linux-grugletdb-segreteria-campo.sh
```

- Set by `DB_ENGINE=grugletdb`, without a DSN, only for `win-local-*` and
  `linux-local-*` builds. See GrugletDB's README for what each platform
  guarantees.
- The runtime comes with the framework's `vendor/`; the data lives in
  `app/<id>/var/db/grugletdb/`.
- The application is initialized directly on GrugletDB, and the CRUD API goes
  through ADOdb.
- The package name has `-grugletdb` before the date, so the SQLite package is kept.

Run offline scaffold tests with Bash and PHP CLI:

```bash
bash tests/test-scaffolding.sh
```

These tests exercise rendering, locale/flags, DSN round-tripping, staging,
file preservation and syntax; they do not download Camila or start a web server.
Full application, database and plugin tests are required before archiving the
old repositories. See `templates/scaffolding/PROVENANCE.md` for source provenance.

---

# Example: Downloading and Running a Local PHP Server

## 1. Download ZIP
```bash
wget https://github.com/linkingtechnologies/peichp/archive/refs/heads/main.zip -O peichp.zip
```

## 2. Unzip
```bash
unzip peichp.zip
cd peichp-main
```

## 3. Make scripts executable
```bash
chmod +x *.sh
```

## 4. Build server (Linux recommended)
```bash
./build-linux-local-php-server.sh 8.3.37 en
```

## 5. Run server
```bash
cd build
./start_server_8080.sh
```

Visit:
```
http://localhost:8080
```

## 6. Stop server
```bash
./stop_server.sh
```

---

# Notes

### Common to Windows & Linux build scripts

- Both scripts override `php.ini` with fixed values:
  - `error_reporting = E_ALL & ~E_DEPRECATED & ~E_STRICT & ~E_NOTICE & ~E_WARNING`
  - `display_errors = On`
  - `max_execution_time = 900`
  - `max_input_vars = 100000`
  - `extension_dir` (see the platform sections below)
  - `upload_max_filesize = 10M`
  - `date.timezone = "Europe/London"`
  - `memory_limit = 256M`

### Windows-specific
- Uses `RunHiddenConsole.exe`  
- PHP and Nginx downloaded as **binaries**
- `extension_dir = "ext"`
- PHP extensions required by the Camila Framework are auto-enabled, detected from:  
  https://github.com/linkingtechnologies/camila-php-framework/blob/master/composer.json

### Linux-specific
- PHP and Nginx **compiled from source**
- `extension_dir` points to the compiled extensions directory
- Extensions are compiled into the build, following the `composer.json` of the framework

#### PHP extensions on Linux

The `ext-*` requirements of the framework's `composer.json` decide the
`./configure` options and the development packages, so no `extension=` line is
needed in `php.ini`. `zlib` is always added, and PHP's default extensions stay
enabled.

A requirement without a rule in `resolve_php_extensions()`
(`build-linux-local-php-server.sh`) stops the build: add the rule there. After
compiling, the script checks `php -m` against the list. An existing binary of
the same PHP version in `build/` is reused, so delete `build/` to recompile.

Limitations:

- `pgsql` is not compiled, so the `DB_ENGINE=postgresql` profile does not work
  with Linux or Docker builds.
- OPcache is not enabled (the Windows script enables it).

---

# Troubleshooting

Permissions:
```bash
chmod +x build-win-local-php-server.sh
```

Convert Windows line endings:
```bash
dos2unix build-win-local-php-server.sh
```
