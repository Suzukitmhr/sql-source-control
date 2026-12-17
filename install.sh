#!/usr/bin/env bash
# Install sql-source-control (ssc) from GitHub.
#
#   curl -fsSL https://raw.githubusercontent.com/Suzukitmhr/sql-source-control/main/install.sh | bash
#
# The package is not published to npm. This script clones the repository into a
# temporary folder, builds it, packs it and installs the package globally.
#
# Environment variables:
#   SSC_REF   Branch or tag to install (default: main).
#   SSC_REPO  Repository URL to clone (default: the GitHub repository).
set -euo pipefail

ref="${SSC_REF:-main}"
repo="${SSC_REPO:-https://github.com/Suzukitmhr/sql-source-control.git}"

fail() {
  echo "ERROR: $1" >&2
  exit 1
}

command -v node >/dev/null 2>&1 ||
  fail 'Node.js is not installed. Install Node.js 18 or later first: https://nodejs.org/'

major="$(node -v | sed -E 's/^v([0-9]+).*/\1/')"
[ "$major" -ge 18 ] || fail "Node.js 18 or later is required (found $(node -v))."

command -v git >/dev/null 2>&1 || fail 'git is not installed.'

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "Cloning $repo ($ref) ..."
git clone --quiet --depth 1 --branch "$ref" "$repo" "$tmp/src"

echo 'Installing dependencies ...'
(cd "$tmp/src" && npm ci --include=dev --no-audit --no-fund --loglevel=error)

echo 'Building ...'
(cd "$tmp/src" && npm run build --silent)
expected="$(cd "$tmp/src" && node -p "require('./package.json').version")"

echo 'Packing ...'
tgz="$(cd "$tmp/src" && npm pack --ignore-scripts --silent | tail -n 1)"

echo 'Installing ssc globally ...'
if ! npm install -g --no-audit --no-fund --loglevel=error "$tmp/src/$tgz"; then
  echo >&2
  echo 'npm install -g failed. If the error is EACCES (permission denied), your global' >&2
  echo 'npm folder is owned by root. Use a Node version manager such as nvm or Volta' >&2
  echo 'instead of running npm with sudo.' >&2
  exit 1
fi

echo
version="$(ssc --version 2>/dev/null || true)"
if [ -z "$version" ]; then
  echo "Installed ssc $expected, but ssc was not found on PATH. Open a new terminal and run: ssc --version"
elif [ "$version" != "$expected" ]; then
  echo "Installed ssc $expected, but another ssc ($version) comes first on PATH: $(command -v ssc)"
else
  echo "Installed: ssc $version"
fi
