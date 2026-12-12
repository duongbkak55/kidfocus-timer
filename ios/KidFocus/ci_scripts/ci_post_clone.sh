#!/bin/sh
set -euo pipefail

# Xcode Cloud post-clone hook for KidFocus iOS.
# 1. Decode GoogleService-Info.plist from secret env var GOOGLE_SERVICE_INFO_PLIST_B64 (if set).
# 2. Inject REVENUECAT_IOS_API_KEY into Info.plist if set in Xcode Cloud environment.
# 3. Regenerate KidFocus.xcodeproj with xcodegen if GoogleService-Info.plist was materialized.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IOS_APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PLIST_PATH="$IOS_APP_DIR/Resources/GoogleService-Info.plist"

if [ -n "${GOOGLE_SERVICE_INFO_PLIST_B64:-}" ]; then
  echo "[ci_post_clone] Writing GoogleService-Info.plist from GOOGLE_SERVICE_INFO_PLIST_B64..."
  printf '%s' "$GOOGLE_SERVICE_INFO_PLIST_B64" | base64 --decode > "$PLIST_PATH"
fi

if [ -n "${REVENUECAT_IOS_API_KEY:-}" ]; then
  echo "[ci_post_clone] Injecting REVENUECAT_IOS_API_KEY into Resources/Info.plist..."
  /usr/libexec/PlistBuddy -c "Set :REVENUECAT_IOS_API_KEY $REVENUECAT_IOS_API_KEY" "$IOS_APP_DIR/Resources/Info.plist" \
    || /usr/libexec/PlistBuddy -c "Add :REVENUECAT_IOS_API_KEY string $REVENUECAT_IOS_API_KEY" "$IOS_APP_DIR/Resources/Info.plist"
fi

if command -v xcodegen >/dev/null 2>&1; then
  echo "[ci_post_clone] Regenerating KidFocus.xcodeproj with xcodegen..."
  (cd "$IOS_APP_DIR" && xcodegen generate)
elif [ -f "$PLIST_PATH" ]; then
  echo "[ci_post_clone] Installing xcodegen via Homebrew to include GoogleService-Info.plist..."
  brew install xcodegen
  (cd "$IOS_APP_DIR" && xcodegen generate)
fi

echo "[ci_post_clone] Done."
