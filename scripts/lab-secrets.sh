#!/usr/bin/env bash
# Makes random lab passwords the first time it runs and loads them into the environment.
# Use it two ways:   source scripts/lab-secrets.sh    (load them)    or    bash scripts/lab-secrets.sh    (just create the files)
# The values live in .lab-secrets.env at the repo root and in compose/.env. Both are git-ignored, so no password is ever committed.
_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
_file="$_root/.lab-secrets.env"
_rand() { od -An -N16 -tx1 /dev/urandom | tr -d ' \n'; }
if [ ! -f "$_file" ]; then
  ( umask 077; printf 'DB_PASSWORD=%s\nGRAFANA_ADMIN_PASSWORD=%s\n' "$(_rand)" "$(_rand)" > "$_file" )
  echo "lab-secrets: created .lab-secrets.env with new random lab passwords"
fi
set -a; . "$_file"; set +a
# Compose reads compose/.env: make it once from the example, with the same database password.
if [ ! -f "$_root/compose/.env" ]; then
  sed "s|^DB_PASSWORD=.*|DB_PASSWORD=${DB_PASSWORD}|" "$_root/compose/.env.example" > "$_root/compose/.env"
fi
unset -f _rand; unset _root _file
