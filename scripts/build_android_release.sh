#!/usr/bin/env bash
set +x
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [[ ! -f android/key.properties ]]; then
  printf 'Configure android/key.properties first. See README.md.\n' >&2
  exit 1
fi

if ! terminal_settings=$(stty -g </dev/tty); then
  printf 'Run this script from a terminal.\n' >&2
  exit 1
fi

trap 'stty "$terminal_settings" </dev/tty' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
stty -echo </dev/tty
printf 'Glidlabbet upload keystore password: ' >&2
if ! IFS= read -r upload_key_password </dev/tty; then
  printf '\nCould not read the password. Run this script from a terminal.\n' >&2
  exit 1
fi
stty "$terminal_settings" </dev/tty
trap - EXIT INT TERM
printf '\n' >&2

if [[ -z "$upload_key_password" ]]; then
  printf 'The keystore password cannot be empty.\n' >&2
  exit 1
fi

GLIDLABBET_UPLOAD_KEY_PASSWORD="$upload_key_password" \
  flutter build appbundle --release "$@"
