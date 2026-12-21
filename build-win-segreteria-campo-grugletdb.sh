#!/bin/bash
# Experimental: same package as build-win-segreteria-campo.sh, on GrugletDB instead of
# SQLite. GrugletDB is alpha: use synthetic data only.

export DB_ENGINE=grugletdb

APP_ID=segreteriacampo
LOCALE=it
APP_NAME="ProtezioNET - Segreteria Campo"
APP_TITLE="Segreteria campo"
APP_GROUP="ProtezioNET"
PLUGIN_NAMES="worktable,segreteria-campo"

./build-worktable-app.sh "win-local-nginx" "$APP_ID" "$LOCALE" "$APP_NAME" "$APP_TITLE" "$APP_GROUP" "$PLUGIN_NAMES" ""
