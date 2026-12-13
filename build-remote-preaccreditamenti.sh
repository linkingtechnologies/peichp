#!/bin/bash

APP_ID=preaccreditamenti
LOCALE=it
APP_NAME="ProtezioNET - Preaccreditamenti"
APP_TITLE="Preaccreditamenti"
APP_GROUP="ProtezioNET"
PLUGIN_NAMES="worktable,preaccreditamenti"
DB_DSN=mysql://utente:password@host:porta/nome_database

./build-worktable-app.sh "remote" "$APP_ID" "$LOCALE" "$APP_NAME" "$APP_TITLE" "$APP_GROUP" "$PLUGIN_NAMES" "$DB_DSN"