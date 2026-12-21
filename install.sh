#!/bin/sh
set -eu

# Pinned minisign public key for release checksum manifests.
# The release manifest must verify against this key; environment overrides are not trusted.
PINNED_MINISIGN_PUBKEY="RWQusezebQCaz+zPtyEAR70g/4QLcHFuPW3C0JyO9+2WJtylXTVe3P1U"

# Public distribution repository for release metadata and assets. Override only
# for forks/testing; production releases are not published to the private source repo.
REPO="${QINDRAL_REPO:-Mitriyweb/Qindral}"
VERSION="latest"
INSTALL_DIR="${QINDRAL_INSTALL_DIR:-$HOME/.local/bin}"
ALLOW_DOWNGRADE=0
TMP=""
STAGE=""
DEST=""
FINALIZED=0

usage() { echo "Usage: install.sh [--version X.Y.Z] [--install-dir DIR] [--allow-downgrade]"; }
cleanup() {
  # If we are interrupted after the rename but before verification, restore the
  # previous binary. Keep the backup until FINALIZED=1.
  if [ "$FINALIZED" -ne 1 ] && [ -n "$STAGE" ] && [ -n "$DEST" ] && [ -e "$DEST" ]; then
    if [ -e "$STAGE/qindral.previous" ]; then
      mv -f "$STAGE/qindral.previous" "$DEST" 2>/dev/null || true
    else
      rm -f "$DEST" 2>/dev/null || true
    fi
  fi
  [ -n "$TMP" ] && rm -rf "$TMP"
  [ -n "$STAGE" ] && rm -rf "$STAGE"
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

# Fail closed until the release public key is pinned in this installer.
if [ -z "$PINNED_MINISIGN_PUBKEY" ]; then
  echo "Release signature verification key is not pinned in this installer; refusing installation." >&2
  exit 1
fi
if ! command -v minisign >/dev/null 2>&1; then echo "minisign is required to verify release signatures." >&2; exit 1; fi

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

TMP="$(mktemp -d)"
ASSET="qindral-macos-universal"
curl -fsSL "$BASE/$ASSET" -o "$TMP/$ASSET"
curl -fsSL "$BASE/checksums.txt" -o "$TMP/checksums.txt"
curl -fsSL "$BASE/checksums.txt.minisig" -o "$TMP/checksums.txt.minisig"

# Verify the signed manifest with the pinned key before trusting any hash.
printf '%s\n' "$PINNED_MINISIGN_PUBKEY" > "$TMP/release.pub"
minisign -Vm "$TMP/checksums.txt" -x "$TMP/checksums.txt.minisig" -p "$TMP/release.pub"
EXPECTED="$(awk -v f="$ASSET" '$2 == f || $2 == "*" f {print $1; exit}' "$TMP/checksums.txt")"
[ -n "$EXPECTED" ] || { echo "Binary checksum missing from signed manifest." >&2; exit 1; }
ACTUAL="$(shasum -a 256 "$TMP/$ASSET" | awk '{print $1}')"
[ "$EXPECTED" = "$ACTUAL" ] || { echo "Binary checksum mismatch." >&2; exit 1; }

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

INSTALLED_AFTER="$(installed_version "$DEST" || true)"
if [ "$INSTALLED_AFTER" != "$VERSION" ]; then
  if [ -e "$STAGE/qindral.previous" ]; then
    mv -f "$STAGE/qindral.previous" "$DEST"
  else
    rm -f "$DEST"
  fi
  echo "Installed binary reported '$INSTALLED_AFTER', expected '$VERSION'; previous installation restored." >&2
  exit 1
fi
FINALIZED=1
echo "Installed Qindral $VERSION to $DEST"
case ":$PATH:" in *":$INSTALL_DIR:"*) ;; *) echo "Add this to your shell profile: export PATH=\"$INSTALL_DIR:\$PATH\"" ;; esac
