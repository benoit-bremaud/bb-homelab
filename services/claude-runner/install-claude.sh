#!/usr/bin/env bash
#
# Install a pinned Claude Code binary as /usr/local/bin/claude for the
# Remote Control server (issue #339, ADR 0015).
#
# Fetches the release manifest and its detached signature, checks the
# signature against the pinned key fingerprint only, downloads the binary
# for this platform and checks its SHA-256 against the manifest. Installs
# into /usr/local/lib/claude-code/<version>/ and points the symlink at it,
# so the previous version stays on disk for a rollback.
#
# Usage:
#   sudo install-claude.sh <version>      e.g. 2.1.350
#   sudo install-claude.sh stable         resolve the current stable version
#
# Exit: 0 installed, 1 bad input, download, signature or checksum failure.

set -euo pipefail

REPO="https://downloads.claude.ai/claude-code-releases"
KEY_URL="https://downloads.claude.ai/keys/claude-code.asc"
KEY_FPR="31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE" # public key fingerprint, gitleaks:allow
PREFIX="/usr/local/lib/claude-code"
MIN_VERSION="2.1.345" # remote-control server mode tested on the Pi

log() { printf '[install-claude] %s\n' "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }

[[ $# -eq 1 ]] || die "usage: $0 <version|stable>"
[[ $EUID -eq 0 ]] || die "run as root (sudo)"
for cmd in curl gpg gpgv jq sha256sum; do
  command -v "$cmd" >/dev/null || die "missing command: $cmd"
done

version="$1"
if [[ "$version" == "stable" ]]; then
  version="$(curl -fsSL "$REPO/stable")"
fi
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "bad version: $version"
[[ "$(printf '%s\n' "$MIN_VERSION" "$version" | sort -V | head -n1)" == "$MIN_VERSION" ]] ||
  die "version $version is below $MIN_VERSION"

case "$(uname -m)" in
  aarch64 | arm64) platform="linux-arm64" ;;
  x86_64) platform="linux-x64" ;;
  *) die "unsupported architecture: $(uname -m)" ;;
esac

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export GNUPGHOME="$work/gnupg"
install -d -m 700 "$GNUPGHOME"

log "version $version, platform $platform"
curl -fsSL "$KEY_URL" -o "$work/key.asc"
gpg --batch --quiet --import "$work/key.asc"
# Verify against a keyring holding the pinned key only: any other key the
# download host might add to key.asc is ignored.
gpg --batch --export "$KEY_FPR" >"$work/trusted.gpg"
[[ -s "$work/trusted.gpg" ]] || die "signing key $KEY_FPR not found"

curl -fsSL "$REPO/$version/manifest.json" -o "$work/manifest.json"
curl -fsSL "$REPO/$version/manifest.json.sig" -o "$work/manifest.json.sig"
gpgv --keyring "$work/trusted.gpg" "$work/manifest.json.sig" "$work/manifest.json" 2>/dev/null ||
  die "manifest signature invalid"

expected="$(jq -r --arg p "$platform" '.platforms[$p].checksum // empty' "$work/manifest.json")"
[[ -n "$expected" ]] || die "no $platform entry in the manifest (keys: $(jq -r '.platforms | keys | join(",")' "$work/manifest.json"))"

curl -fsSL "$REPO/$version/$platform/claude" -o "$work/claude"
echo "$expected  $work/claude" | sha256sum --check --quiet - || die "checksum mismatch"

install -d -m 755 "$PREFIX/$version"
install -m 755 "$work/claude" "$PREFIX/$version/claude"
ln -sfn "$PREFIX/$version/claude" /usr/local/bin/claude
log "installed: $(/usr/local/bin/claude --version)"
