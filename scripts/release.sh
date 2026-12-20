#!/bin/sh
# Publishes Yonder for Homebrew: builds and signs Yonder.app (bundle.sh),
# zips it, attaches the zip to a new GitHub release v<VERSION> of this repo
# (tagged at the commit that was built), and points the tap's
# Casks/yonder.rb at it (writing the cask on the first release).
#   YONDER_SIGN_IDENTITY=<name> [YONDER_SIGN_KEYCHAIN=<path>] scripts/release.sh
# The version comes from the VERSION file. Bump it for every release: an
# existing release is never replaced. Needs gh, logged in, and a clean tree
# that is pushed.
# Releases need an explicit, stable identity: an Apple Development
# certificate carries its owner's name and team, and an ad-hoc signature
# changes with every build. If the keychain is locked, set
# YONDER_SIGN_KEYCHAIN_PASSWORD_FILE to unlock it.
set -eu
cd "$(dirname "$0")/.."

: "${YONDER_SIGN_IDENTITY:?set YONDER_SIGN_IDENTITY to the identity releases are signed with}"
[ "$YONDER_SIGN_IDENTITY" != "-" ] || { echo "Releases aren't signed ad hoc." >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first." >&2; exit 1; }
git fetch --quiet origin
COMMIT=$(git rev-parse HEAD)
[ "$COMMIT" = "$(git rev-parse '@{upstream}')" ] || { echo "Push this commit first." >&2; exit 1; }

REPO=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
TAP_REPO="${TAP_REPO:-${REPO%%/*}/homebrew-tap}"
TAP="${TAP_REPO%%/*}/${TAP_REPO#*/homebrew-}"   # owner/homebrew-x is the tap owner/x
VERSION=$(cat VERSION)
TAG="v$VERSION"
ZIP="build/Yonder-$VERSION.zip"
if gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
    echo "Release $TAG exists already: bump VERSION." >&2
    exit 1
fi

if [ -n "${YONDER_SIGN_KEYCHAIN:-}" ] && [ -n "${YONDER_SIGN_KEYCHAIN_PASSWORD_FILE:-}" ]; then
    security unlock-keychain -p "$(cat "$YONDER_SIGN_KEYCHAIN_PASSWORD_FILE")" "$YONDER_SIGN_KEYCHAIN"
fi
YONDER_BUILD_CONFIG=release scripts/bundle.sh
# The signer (codesign shows it from -dvv on). An Apple Development
# certificate carries its owner's name and team; none means ad hoc.
AUTHORITY=$(codesign -dvv build/Yonder.app 2>&1 | sed -n 's/^Authority=//p' | head -1)
case "$AUTHORITY" in
    "" | "Apple Development"*)
        echo "build/Yonder.app isn't signed with a release identity (${AUTHORITY:-ad hoc}); not releasing it." >&2
        exit 1 ;;
esac
# Nothing about the Mac that built it goes out: no file paths under its
# home folder (a debug map, say) anywhere in the app.
if LC_ALL=C grep -r -a -q -F "$HOME/" build/Yonder.app; then
    echo "build/Yonder.app mentions this Mac's home folder; not releasing it." >&2
    exit 1
fi
rm -f "$ZIP"
# ditto keeps the code signature intact (zip may not). Nothing from this
# Mac's file metadata goes in: no extended attributes, resource forks,
# quarantine flags or ACLs.
ditto -c -k --norsrc --noextattr --noqtn --noacl --keepParent build/Yonder.app "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)

gh release create "$TAG" "$ZIP" -R "$REPO" --target "$COMMIT" --title "Yonder $VERSION" \
    --notes "Yonder $VERSION for macOS 14 or later on Apple Silicon. Install with: brew install --cask $TAP/yonder"

# Update the cask in a fresh clone of the tap, committing as the account's
# GitHub noreply address.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
gh repo clone "$TAP_REPO" "$TMP/tap" -- --quiet
LOGIN=$(gh api user --jq .login)
NOREPLY="$(gh api user --jq .id)+$LOGIN@users.noreply.github.com"
CASK="$TMP/tap/Casks/yonder.rb"
if [ ! -f "$CASK" ]; then
    mkdir -p "$TMP/tap/Casks"
    cat > "$CASK" <<RUBY
cask "yonder" do
  version "$VERSION"
  sha256 "$SHA"

  url "https://github.com/$REPO/releases/download/v#{version}/Yonder-#{version}.zip"
  name "Yonder"
  desc "Reminds you to look away from the screen: 15 seconds every 20 minutes"
  homepage "https://github.com/$REPO"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Yonder.app"

  # Yonder isn't notarized, so macOS would refuse to open it the first time;
  # clearing the quarantine flag lets it open like a locally built app.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/Yonder.app"]
  end

  uninstall quit: "app.yonder.breaks"

  zap trash: "~/Library/Preferences/app.yonder.breaks.plist"
end
RUBY
    git -C "$TMP/tap" add Casks/yonder.rb
fi
sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
if ! git -C "$TMP/tap" diff --quiet HEAD -- Casks/yonder.rb; then
    git -C "$TMP/tap" -c user.name="$LOGIN" -c user.email="$NOREPLY" commit --quiet -m "yonder $VERSION" -- Casks/yonder.rb
    git -C "$TMP/tap" push --quiet
fi
echo "Released Yonder $VERSION ($SHA). Update with: brew update && brew upgrade --cask yonder"
