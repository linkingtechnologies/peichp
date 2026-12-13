#!/bin/bash

APP_ID=preaccreditamenti
LOCALE=it
APP_NAME="ProtezioNET - Preaccreditamenti"
APP_TITLE="Preaccreditamenti"
APP_GROUP="ProtezioNET"
PLUGIN_NAMES="worktable,preaccreditamenti"

./build-worktable-app.sh "win-local-nginx" "$APP_ID" "$LOCALE" "$APP_NAME" "$APP_TITLE" "$APP_GROUP" "$PLUGIN_NAMES" ""