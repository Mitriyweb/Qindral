#!/bin/sh
set -eu

# Pinned minisign public key for release checksum manifests (key ID 5F209BED977DA7D1).
# The release manifest must verify against this key; environment overrides are not trusted.
PINNED_MINISIGN_PUBKEY="untrusted comment: minisign public key 5F209BED977DA7D1\nRWTRp32X7ZsgX/kkGN7J2+M1gAQ/mS7qQjA7tz9L37Yba3JiFL58g3Ke"

# Public distribution repository for release metadata and assets. Override only
# for forks/testing; production releases are not published to the private source repo.
if [ "${QINDRAL_REPO+x}" = x ]; then
  REPO="$QINDRAL_REPO"
else
  REPO="Mitriyweb/Qindral"
fi
VERSION="latest"
INSTALL_DIR="${QINDRAL_INSTALL_DIR:-$HOME/.local/bin}"
ALLOW_DOWNGRADE=0
TMP=""
STAGE=""
DEST=""
REPLACED=0
FINALIZED=0

usage() { echo "Usage: install.sh [--version X.Y.Z] [--install-dir DIR] [--allow-downgrade]"; }
cleanup() {
  # If we are interrupted after the rename but before verification, restore the
  # previous binary. Keep the backup until FINALIZED=1. Only touch DEST after a
  # replacement has actually happened, so earlier failures leave it untouched.
  if [ "$FINALIZED" -ne 1 ] && [ "$REPLACED" -eq 1 ] && [ -n "$STAGE" ] && [ -n "$DEST" ]; then
    if [ -e "$STAGE/qindral.previous" ]; then
      mv -f "$STAGE/qindral.previous" "$DEST" 2>/dev/null || true
    else
      rm -f "$DEST" 2>/dev/null || true
    fi
  fi
  if [ -n "$TMP" ]; then rm -rf "$TMP"; fi
  if [ -n "$STAGE" ]; then rm -rf "$STAGE"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 129' HUP
trap 'exit 143' TERM

while [ "$#" -gt 0 ]; do
  case "$1" in
    --version) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; VERSION="$2"; shift 2 ;;
    --install-dir) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; INSTALL_DIR="$2"; shift 2 ;;
    --allow-downgrade) ALLOW_DOWNGRADE=1; shift ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

case "$(uname -s)" in Darwin) ;; *) echo "Qindral installer currently supports macOS only." >&2; exit 1 ;; esac
case "$(uname -m)" in arm64|x86_64) ;; *) echo "Unsupported macOS architecture: $(uname -m)" >&2; exit 1 ;; esac
valid_repo() {
  printf '%s\n' "$1" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*$'
}
valid_repo "$REPO" || { echo "QINDRAL_REPO must be valid owner/repository coordinates." >&2; exit 1; }
valid_version() {
  printf '%s\n' "$1" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(\.(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*)?(\+[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$'
}
case "$VERSION" in ""|*[!0-9A-Za-z.+-]*) echo "Invalid version: $VERSION" >&2; exit 2 ;; esac
if [ "$VERSION" != "latest" ] && ! valid_version "$VERSION"; then
  echo "Invalid SemVer version: $VERSION" >&2
  exit 2
fi

# Fail closed unless a complete, well-formed minisign public key is pinned in
# this installer source. Environment-provided keys are deliberately ignored.
if [ -z "$PINNED_MINISIGN_PUBKEY" ]; then
  echo "Release signature verification key is not pinned in this installer; refusing installation." >&2
  exit 1
fi
PINNED_KEY_FILE_CONTENT="$(printf '%b\n' "$PINNED_MINISIGN_PUBKEY")"
PINNED_KEY_LINES="$(printf '%s\n' "$PINNED_KEY_FILE_CONTENT" | wc -l | tr -d ' ')"
if [ "$PINNED_KEY_LINES" -ne 2 ]; then
  echo "Pinned Minisign public key is malformed (expected comment and key lines); refusing installation." >&2
  exit 1
fi
PINNED_KEY_COMMENT="$(printf '%s\n' "$PINNED_KEY_FILE_CONTENT" | sed -n '1p')"
PINNED_KEY_PAYLOAD="$(printf '%s\n' "$PINNED_KEY_FILE_CONTENT" | sed -n '2p')"
if ! printf '%s\n' "$PINNED_KEY_COMMENT" | grep -Eq '^untrusted comment: minisign public key [0-9A-F]{16}$'; then
  echo "Pinned Minisign public key has an invalid comment or key ID; refusing installation." >&2
  exit 1
fi
if ! printf '%s\n' "$PINNED_KEY_PAYLOAD" | grep -Eq '^[A-Za-z0-9+/]{56}$'; then
  echo "Pinned Minisign public key payload is malformed; refusing installation." >&2
  exit 1
fi
if ! command -v minisign >/dev/null 2>&1; then echo "minisign is required to verify release signatures." >&2; exit 1; fi
if ! command -v base64 >/dev/null 2>&1 || ! command -v od >/dev/null 2>&1; then
  echo "base64 and od are required to validate the pinned Minisign public key." >&2
  exit 1
fi
TMP="$(mktemp -d "${TMPDIR:-/tmp}/qindral-installer.XXXXXX")"
# This installer rejects non-Darwin hosts above; macOS base64 supports -D/--decode.
if ! printf '%s' "$PINNED_KEY_PAYLOAD" | base64 -D > "$TMP/release-key.raw" 2>/dev/null; then
  echo "Pinned Minisign public key payload is not valid base64; refusing installation." >&2
  exit 1
fi
RAW_KEY_LENGTH="$(wc -c < "$TMP/release-key.raw" | tr -d ' ')"
RAW_KEY_ALGORITHM="$(od -An -tc -N2 "$TMP/release-key.raw" | tr -d ' \n')"
RAW_KEY_ID="$(od -An -tx1 -j2 -N8 "$TMP/release-key.raw" | awk '{ for (i = 1; i <= NF; i++) bytes[i] = $i } END { for (i = 8; i >= 1; i--) printf "%s", toupper(bytes[i]) }')"
PINNED_KEY_ID="${PINNED_KEY_COMMENT##* }"
if [ "$RAW_KEY_LENGTH" -ne 42 ] || [ "$RAW_KEY_ALGORITHM" != "Ed" ] || [ "$RAW_KEY_ID" != "$PINNED_KEY_ID" ]; then
  echo "Pinned Minisign public key has an invalid algorithm, length, or key ID; refusing installation." >&2
  exit 1
fi

if [ "$VERSION" = "latest" ]; then
  API="https://api.github.com/repos/$REPO/releases/latest"
  JSON="$(curl -fsSL "$API")"
  VERSION="$(printf '%s' "$JSON" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\{0,1\}\([^"]*\)".*/\1/p' | head -n 1)"
fi
[ -n "$VERSION" ] || { echo "Could not resolve release version." >&2; exit 1; }
if ! valid_version "$VERSION"; then
  echo "Resolved release version is not valid SemVer: $VERSION" >&2
  exit 1
fi
TAG="v$VERSION"
BASE="https://github.com/$REPO/releases/download/$TAG"

ASSET="qindral-macos-universal"
curl -fsSL "$BASE/checksums.txt" -o "$TMP/checksums.txt"
curl -fsSL "$BASE/checksums.txt.minisig" -o "$TMP/checksums.txt.minisig"

# Verify the signed manifest with the pinned key before trusting any hash or
# downloading the binary. The escaped constant was decoded above; write the two
# parsed lines separately so minisign receives a real two-line key file.
printf '%s\n' "$PINNED_KEY_COMMENT" "$PINNED_KEY_PAYLOAD" > "$TMP/release.pub"
if ! minisign -Vm "$TMP/checksums.txt" -x "$TMP/checksums.txt.minisig" -p "$TMP/release.pub"; then
  echo "Release checksum signature verification failed; refusing installation." >&2
  exit 1
fi
echo "Release checksum signature verified."
EXPECTED="$(awk -v f="$ASSET" '$2 == f || $2 == "*" f {print $1; exit}' "$TMP/checksums.txt")"
if [ -z "$EXPECTED" ]; then
  echo "Binary checksum missing from signed manifest." >&2
  exit 1
fi
if ! printf '%s\n' "$EXPECTED" | grep -Eq '^[0-9a-fA-F]{64}$'; then
  echo "Binary checksum in signed manifest is malformed." >&2
  exit 1
fi

echo "Downloading release asset: $ASSET"
curl -fsSL "$BASE/$ASSET" -o "$TMP/$ASSET"
ACTUAL="$(shasum -a 256 "$TMP/$ASSET" | awk '{print $1}')"
[ "$EXPECTED" = "$ACTUAL" ] || { echo "Binary checksum mismatch." >&2; exit 1; }
echo "Release binary SHA-256 checksum verified."

DEST="$INSTALL_DIR/qindral"

# Compare SemVer including prerelease precedence: returns 0 when $1 > $2.
version_gt() {
  awk -v a="$1" -v b="$2" '
    function cmp_pre(x, y,   nx, ny, i, xs, ys, xn, yn) {
      if (x == "" && y == "") return 0;
      if (x == "") return 1;
      if (y == "") return -1;
      nx = split(x, xs, "."); ny = split(y, ys, ".");
      for (i = 1; i <= nx && i <= ny; i++) {
        xn = (xs[i] ~ /^[0-9]+$/); yn = (ys[i] ~ /^[0-9]+$/);
        if (xn && yn) {
          if (length(xs[i]) != length(ys[i])) return (length(xs[i]) > length(ys[i])) ? 1 : -1;
          if (xs[i] > ys[i]) return 1;
          if (xs[i] < ys[i]) return -1;
        } else if (xn) {
          return -1;
        } else if (yn) {
          return 1;
        } else {
          if (xs[i] > ys[i]) return 1;
          if (xs[i] < ys[i]) return -1;
        }
      }
      if (nx > ny) return 1;
      if (nx < ny) return -1;
      return 0;
    }
    BEGIN {
      sub(/\+.*/, "", a); sub(/\+.*/, "", b);
      ia = index(a, "-"); if (ia) { ca = substr(a, 1, ia - 1); pa = substr(a, ia + 1) } else { ca = a; pa = "" }
      ib = index(b, "-"); if (ib) { cb = substr(b, 1, ib - 1); pb = substr(b, ib + 1) } else { cb = b; pb = "" }
      split(ca, A, "."); split(cb, B, ".");
      for (i = 1; i <= 3; i++) {
        if (length(A[i]) != length(B[i])) exit (length(A[i]) > length(B[i])) ? 0 : 1;
        if (A[i] > B[i]) exit 0;
        if (A[i] < B[i]) exit 1;
      }
      c = cmp_pre(pa, pb);
      exit (c > 0) ? 0 : 1;
    }
  '
}

installed_version() {
  "$1" --version 2>/dev/null | awk '{print $NF}'
}

if [ -x "$DEST" ]; then
  INSTALLED_VERSION="$(installed_version "$DEST" || true)"
  if [ -z "$INSTALLED_VERSION" ] || ! valid_version "$INSTALLED_VERSION"; then
    if [ "$ALLOW_DOWNGRADE" -ne 1 ]; then
      echo "Cannot determine the installed version from $DEST; refusing to replace it." >&2
      echo "Pass --allow-downgrade to override this safety check." >&2
      exit 1
    fi
  elif version_gt "$INSTALLED_VERSION" "$VERSION" && [ "$ALLOW_DOWNGRADE" -ne 1 ]; then
    echo "Installed version $INSTALLED_VERSION is newer than requested $VERSION." >&2
    echo "Pass --allow-downgrade to install an older version deliberately." >&2
    exit 1
  fi
fi

mkdir -p "$INSTALL_DIR"
chmod 755 "$TMP/$ASSET"

# Stage on the destination filesystem so the replacement is an atomic rename.
STAGE="$(mktemp -d "$INSTALL_DIR/.qindral-stage.XXXXXX")"
cp "$TMP/$ASSET" "$STAGE/qindral.new"
chmod 755 "$STAGE/qindral.new"
STAGED_VERSION="$(installed_version "$STAGE/qindral.new" || true)"
if [ "$STAGED_VERSION" != "$VERSION" ]; then
  echo "Staged binary reports version '$STAGED_VERSION', expected '$VERSION'; refusing to install." >&2
  exit 1
fi
if [ -e "$DEST" ]; then cp "$DEST" "$STAGE/qindral.previous"; fi
# Same-directory rename is atomic. The backup stays on the same filesystem.
mv -f "$STAGE/qindral.new" "$DEST"
REPLACED=1

INSTALLED_AFTER="$(installed_version "$DEST" || true)"
if [ "$INSTALLED_AFTER" != "$VERSION" ]; then
  if [ -e "$STAGE/qindral.previous" ]; then
    mv -f "$STAGE/qindral.previous" "$DEST"
  else
    rm -f "$DEST"
  fi
  REPLACED=0
  echo "Installed binary reported '$INSTALLED_AFTER', expected '$VERSION'; previous installation restored." >&2
  exit 1
fi
FINALIZED=1
echo "Installed Qindral $VERSION to $DEST"
case ":$PATH:" in *":$INSTALL_DIR:"*) ;; *) echo "Add this to your shell profile: export PATH=\"$INSTALL_DIR:\$PATH\"" ;; esac
