#!/bin/bash
# Experimental: GrugletDB is alpha, use synthetic data only.
export DB_ENGINE=grugletdb
exec "$(dirname "$0")/build-app.sh" segreteria-campo linux-local-nginx
