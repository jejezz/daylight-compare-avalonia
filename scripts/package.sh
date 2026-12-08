#!/usr/bin/env bash
#
# Build this OS's release package of an Avalonia (.NET NativeAOT) app on this
# machine and upload it to the GitHub release. Run it once on each OS the app
# ships: a Mac, a Windows PC (Git Bash), a Linux machine. NativeAOT cannot
# cross-compile between operating systems. From
# jejezz/application-release-templates avalonia/ @ conventions-v1 — the
# counterpart of desktop/scripts/package.sh (conventions/workflow.md).
#
#   scripts/package.sh                    build into dist/ only (build check)
#   scripts/package.sh --upload vX.Y.Z    build, then upload to release vX.Y.Z
#   scripts/package.sh --check            list what this machine is missing
#
# The checkout must be the tagged commit. If the release does not exist yet it
# is created as a DRAFT: publish it once every OS has uploaded.
#
#   macOS    dist/<FileName>-<version>-macos-arm64.dmg (signed, notarized)
#            needs: create-dmg, a "Developer ID Application" certificate in the
#            keychain, and notarytool credentials stored once with
#              xcrun notarytool store-credentials daylight-notary \
#                --apple-id <Apple ID> --team-id <Team ID>
#            (SIGN_IDENTITY and NOTARY_PROFILE override the defaults)
#   Windows  dist/<FileName>-<version>-windows-x64-setup.exe
#            needs: Visual Studio C++ tools (NativeAOT links with MSVC) and
#            Inno Setup 6 (ISCC env var overrides the location)
#   Linux    dist/<FileName>-<version>-linux-x64.tar.gz
#            needs: clang zlib1g-dev
#
# It uses the app's own scripts: publish-aot.ps1 / publish-aot.sh (NativeAOT
# publish into publish/aot), package-macos.sh and package-linux.sh. Names and
# version come from Directory.Build.props.

set -euo pipefail

# --- this app ---------------------------------------------------------------
# An app changes only this block, so the rest stays the template's.

# .NET SDK major version (TargetFramework net10.0).
DOTNET_MAJOR=10
# The OSes this app ships. Running on another one stops.
PLATFORMS="macos windows linux"
# The Mac build: runtime identifier and the architecture in the DMG name.
MACOS_RID=osx-arm64
MACOS_ARCH=arm64
# Unit test projects run before the publish.
TESTS="tests/*.Domain.Tests tests/*.Data.Tests tests/*.Services.Tests"

# What else this machine needs, with need_command (defined below).
app_tools() { :; }
# Runs at the repository root before the tests and the publish (export
# MSBuild properties as environment variables here).
app_before_build() { :; }

# --- end of this app --------------------------------------------------------

die() { echo "error: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }
usage() { grep '^#   scripts/package.sh' "$0" | sed 's/^# *//'; exit 1; }

TAG=
CHECK=
case "${1:-}" in
  --check) [ $# -eq 1 ] || usage; CHECK=yes ;;
  "") [ $# -eq 0 ] || usage ;;
  --upload) [ $# -eq 2 ] || usage; TAG="$2" ;;
  *) usage ;;
esac

cd "$(git rev-parse --show-toplevel)"
ROOT=$PWD
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
export LANG="${LANG:-en_US.UTF-8}"
# Windows Python prints in the console code page (cp949) otherwise.
export PYTHONUTF8=1

case "$(uname -s)" in
  Darwin) TARGET_OS=macos ;;
  MINGW* | MSYS* | CYGWIN*) TARGET_OS=windows ;;
  Linux) TARGET_OS=linux ;;
  *) die "unsupported OS" ;;
esac
case " $PLATFORMS " in *" $TARGET_OS "*) ;; *) die "this app ships for $PLATFORMS, not $TARGET_OS" ;; esac

# --- what this machine needs ------------------------------------------------

# One line per item, read by --check and by Daylight Taskbench:
#   [ok|missing|warn] <id> | <command that fixes it>
MISSING=0
item() {
  printf '[%s] %s%s\n' "$1" "$2" "${3:+ | $3}"
  if [ "$1" = missing ]; then MISSING=$((MISSING + 1)); fi
}
# For app_tools: need_command <command> [command that installs it]
need_command() {
  if command -v "$1" >/dev/null; then item ok "$1"; else item missing "$1" "${2:-}"; fi
}

# $1 = yes when the package will be uploaded (needs gh).
check_tools() {
  case "$TARGET_OS" in
    macos) GH_INSTALL="brew install gh"; DOTNET_INSTALL="brew install --cask dotnet-sdk" ;;
    linux) GH_INSTALL="sudo apt-get install -y gh"; DOTNET_INSTALL="sudo apt-get install -y dotnet-sdk-$DOTNET_MAJOR.0" ;;
    *) GH_INSTALL="winget install GitHub.cli"; DOTNET_INSTALL="winget install Microsoft.DotNet.SDK.$DOTNET_MAJOR" ;;
  esac

  if command -v dotnet >/dev/null && dotnet --list-sdks 2>/dev/null | grep -q "^$DOTNET_MAJOR\."; then item ok dotnet
  else item missing dotnet "$DOTNET_INSTALL"; fi
  if [ "$1" = yes ]; then
    if ! command -v gh >/dev/null; then item missing gh "$GH_INSTALL"
    elif ! gh auth status >/dev/null 2>&1; then item missing gh-auth "gh auth login"
    else item ok gh; fi
  fi

  if [ "$TARGET_OS" = macos ]; then
    if xcrun --find codesign >/dev/null 2>&1; then item ok xcode
    else item missing xcode "xcode-select --install"; fi
    if command -v create-dmg >/dev/null; then item ok create-dmg; else item missing create-dmg "brew install create-dmg"; fi
    SIGN_IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning \
      | grep -m1 "Developer ID Application" | sed -E 's/.*"(.*)"/\1/' || true)}"
    if [ -n "$SIGN_IDENTITY" ]; then item ok developer-id; else item missing developer-id; fi
    NOTARY_PROFILE="${NOTARY_PROFILE:-daylight-notary}"
    if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then item ok notary
    else item missing notary "xcrun notarytool store-credentials $NOTARY_PROFILE --apple-id <Apple ID> --team-id <Team ID>"; fi
  elif [ "$TARGET_OS" = linux ]; then
    if command -v clang >/dev/null && dpkg -s zlib1g-dev >/dev/null 2>&1; then item ok linux-tools
    else item missing linux-tools "sudo apt-get install -y clang zlib1g-dev"; fi
  else
    VSWHERE="/c/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe"
    if [ -f "$VSWHERE" ] && [ -n "$("$VSWHERE" -latest -products '*' \
      -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)" ]; then
      item ok visual-studio
    else
      item missing visual-studio 'winget install Microsoft.VisualStudio.2022.Community --override "--add Microsoft.VisualStudio.Workload.NativeDesktop --includeRecommended"'
    fi
    if [ -z "${ISCC:-}" ]; then
      for candidate in \
        "/c/Program Files (x86)/Inno Setup 6/ISCC.exe" \
        "/c/Program Files/Inno Setup 6/ISCC.exe" \
        "$(cygpath -u "${LOCALAPPDATA:-}" 2>/dev/null || true)/Programs/Inno Setup 6/ISCC.exe"; do
        [ -f "$candidate" ] && ISCC="$candidate" && break
      done
    fi
    if [ -n "${ISCC:-}" ]; then item ok inno-setup; else item missing inno-setup "winget install JRSoftware.InnoSetup"; fi
  fi
  app_tools
}

if [ -n "$CHECK" ]; then
  check_tools yes
  [ "$MISSING" -eq 0 ] || exit 1
  exit 0
fi

# --- version and names (Directory.Build.props, conventions/identity.md §2) --

prop() { sed -n "s:.*<$1>\([^<]*\)</$1>.*:\1:p" Directory.Build.props | head -1 | tr -d '\r'; }
VERSION=$(prop AppVersion)
DISPLAY_NAME=$(prop AppDisplayName)
FILE_NAME=$(prop AppFileName)
APP_ID=$(prop AppId)
BUILD=$(prop AppBuild)
COPYRIGHT="Copyright © $(prop AppFirstReleaseYear) $(prop AppCopyrightHolder)"
[ -n "$VERSION" ] && [ -n "$DISPLAY_NAME" ] && [ -n "$FILE_NAME" ] && [ -n "$APP_ID" ] && [ -n "$BUILD" ] \
  || die "Directory.Build.props needs AppVersion, AppDisplayName, AppFileName, AppId and AppBuild"
case "$VERSION" in *-*) PRERELEASE=true ;; *) PRERELEASE=false ;; esac

# --- release checks, before the long build ---------------------------------

step "Checking this machine"
check_tools "${TAG:+yes}"
[ "$MISSING" -eq 0 ] || die "$MISSING item(s) missing — see the [missing] lines above"

if [ -n "$TAG" ]; then
  [ "$TAG" = "v$VERSION" ] || die "tag $TAG does not match AppVersion $VERSION in Directory.Build.props — switch to the tagged commit: git switch --detach $TAG"
  git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || git fetch -q origin "refs/tags/$TAG:refs/tags/$TAG" \
    || die "tag $TAG does not exist"
  [ "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$TAG^{tree}")" ] \
    || die "the checkout differs from $TAG — switch to it: git switch --detach $TAG"
  [ -z "$(git status --porcelain --untracked-files=no)" ] || die "tracked files have uncommitted changes"
  for workflow in .github/workflows/release-ci.yml .github/workflows/release.yml; do
    if [ -f "$workflow" ] && grep -A1 -E '^[[:space:]]+push:' "$workflow" | grep -qE '^[[:space:]]+tags:'; then
      die "$workflow releases on tag push — use CI, or delete that file to release locally (conventions/workflow.md)"
    fi
  done
  [ -n "$(git ls-remote --tags origin "refs/tags/$TAG")" ] || die "tag $TAG is not pushed to origin"
fi

# --- test, publish, package -------------------------------------------------

app_before_build

# The tests were written on Windows: there they must pass; elsewhere a failure
# is reported but does not stop the package (as in the CI workflow).
step "Unit tests"
for project in $TESTS; do
  [ -d "$project" ] || continue
  if ! dotnet test "$project" -c Release; then
    [ "$TARGET_OS" = windows ] || { echo "warning: $project failed on $TARGET_OS (not blocking)" >&2; continue; }
    die "$project failed"
  fi
done

mkdir -p dist
if [ "$TARGET_OS" = windows ]; then
  step "Publishing $DISPLAY_NAME $VERSION (NativeAOT, win-x64)"
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/publish-aot.ps1

  step "Packaging installer"
  ASSET="$ROOT/dist/$FILE_NAME-$VERSION-windows-x64-setup.exe"
  rm -f "$ASSET"
  # Keep Git Bash from rewriting ISCC's /D switches into Windows paths.
  MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' "$ISCC" \
    "/DMyAppName=$DISPLAY_NAME" \
    "/DMyFileName=$FILE_NAME" \
    "/DMyAppVersion=$VERSION" \
    "/DMyAppNumericVersion=${VERSION%%-*}" \
    "/DMyAppExeName=$FILE_NAME.exe" \
    installer/windows/app.iss
  [ -f "$ASSET" ] || die "Inno Setup did not produce $ASSET"
elif [ "$TARGET_OS" = linux ]; then
  step "Publishing $DISPLAY_NAME $VERSION (NativeAOT, linux-x64)"
  bash scripts/publish-aot.sh linux-x64

  step "Packaging tarball"
  ASSET="$ROOT/dist/$FILE_NAME-$VERSION-linux-x64.tar.gz"
  FILE_NAME="$FILE_NAME" DISPLAY_NAME="$DISPLAY_NAME" APP_ID="$APP_ID" VERSION="$VERSION" \
    bash scripts/package-linux.sh
  [ -f "$ASSET" ] || die "package-linux.sh did not produce $ASSET"
else
  step "Publishing $DISPLAY_NAME $VERSION (NativeAOT, $MACOS_RID)"
  bash scripts/publish-aot.sh "$MACOS_RID"

  step "Packaging app and DMG (signing with $SIGN_IDENTITY)"
  ASSET="$ROOT/dist/$FILE_NAME-$VERSION-macos-$MACOS_ARCH.dmg"
  FILE_NAME="$FILE_NAME" DISPLAY_NAME="$DISPLAY_NAME" APP_ID="$APP_ID" VERSION="$VERSION" \
    BUILD="$BUILD" COPYRIGHT="$COPYRIGHT" ARCH="$MACOS_ARCH" SIGN_IDENTITY="$SIGN_IDENTITY" \
    bash scripts/package-macos.sh
  [ -f "$ASSET" ] || die "package-macos.sh did not produce $ASSET"
  codesign --force --sign "$SIGN_IDENTITY" --timestamp "$ASSET"

  step "Notarizing (this can take several minutes)"
  xcrun notarytool submit "$ASSET" --keychain-profile "$NOTARY_PROFILE" --wait
  # Fails when notarization was rejected: there is no ticket to staple. Staple
  # also fails on a brief network drop (-1005), so try a few times.
  for attempt in 1 2 3 4 5; do
    if xcrun stapler staple "$ASSET"; then break; fi
    [ "$attempt" != 5 ] || die "stapler staple failed $attempt times"
    sleep $((attempt * 15))
  done
fi

echo "Package: $ASSET"
[ -n "$TAG" ] || exit 0

# --- upload (same as desktop/scripts/package.sh) ----------------------------

step "Uploading to release $TAG"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if ! gh release view "$TAG" >/dev/null 2>&1; then
  REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
  gh api -X POST "repos/$REPO/releases/generate-notes" -f tag_name="$TAG" --jq .body > "$TMP/notes.md"
  if [ -f .github/release-notes-header.md ]; then
    printf '\n\n---\n\n' >> "$TMP/notes.md"
    cat .github/release-notes-header.md >> "$TMP/notes.md"
  fi
  ARGS=(--draft --verify-tag --title "$DISPLAY_NAME $TAG" --notes-file "$TMP/notes.md")
  [ "$PRERELEASE" = true ] && ARGS+=(--prerelease)
  gh release create "$TAG" "${ARGS[@]}"
fi

gh release upload "$TAG" "$ASSET" --clobber

# One SHA256SUMS.txt for all OSes: replace only this package's line.
NAME=$(basename "$ASSET")
if command -v sha256sum >/dev/null; then
  HASH=$(sha256sum "$ASSET" | awk '{print $1}')
else
  HASH=$(shasum -a 256 "$ASSET" | awk '{print $1}')
fi
ASSETS=$(gh release view "$TAG" --json assets --jq '.assets[].name' | tr -d '\r')
: > "$TMP/old"
if printf '%s\n' "$ASSETS" | grep -qx 'SHA256SUMS.txt'; then
  # A failed download must stop here, or the other OS's line would be lost.
  gh release download "$TAG" --pattern SHA256SUMS.txt --dir "$TMP"
  tr -d '\r' < "$TMP/SHA256SUMS.txt" > "$TMP/old"
fi
{
  awk -v name="$NAME" '{ file = $2; sub(/^\*/, "", file) } NF == 2 && file != name' "$TMP/old"
  printf '%s  %s\n' "$HASH" "$NAME"
} | sort -k2 > "$TMP/SHA256SUMS.txt"
gh release upload "$TAG" "$TMP/SHA256SUMS.txt" --clobber

step "Uploaded $NAME"
cat "$TMP/SHA256SUMS.txt"
if [ "$(gh release view "$TAG" --json isDraft --jq .isDraft | tr -d '\r')" = true ]; then
  echo "The release is still a draft. Publish it when every OS has uploaded."
fi
