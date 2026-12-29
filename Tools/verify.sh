#!/bin/sh
# Run from the project root. --portable explicitly omits native iOS verification.
set -eu
python3 Tools/check_monetization.py
python3 -m unittest discover -s Tools/ContentBuilder -v
if [ "${1:-}" = "--portable" ]; then
  printf '%s\n' 'Portable checks only. Xcode, SDK linking, iOS UI and StoreKit have NOT been tested.'
  exit 0
fi
if ! command -v xcodebuild >/dev/null 2>&1; then
  printf '%s\n' 'Native verification blocked: install/run Xcode on a Mac. Portable success is not a Release build.' >&2
  exit 2
fi
if [ -z "${TEST_DESTINATION:-}" ]; then
  printf '%s\n' 'Set TEST_DESTINATION to an installed iOS 17+ simulator (xcodebuild -showdestinations). Tests will not silently be skipped.' >&2
  exit 2
fi
xcodebuild -jobs "${XCODEBUILD_JOBS:-1}" -resolvePackageDependencies -project HangulStudy.xcodeproj -scheme HangulStudy
xcodebuild -jobs "${XCODEBUILD_JOBS:-1}" -project HangulStudy.xcodeproj -scheme HangulStudy \
  -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
xcodebuild -jobs "${XCODEBUILD_JOBS:-1}" -project HangulStudy.xcodeproj -scheme HangulStudy \
  -configuration Release -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
# Also check device architecture; signing/distribution archive remains an owner release step.
xcodebuild -jobs "${XCODEBUILD_JOBS:-1}" -project HangulStudy.xcodeproj -scheme HangulStudy \
  -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
# Debug's official demo IDs cannot expose an ads-disabled Release startup crash.
# Exercise the actual Release app as well; the UI-only scheme cannot clear a
# purchase cache or run the Simulator-only StoreKit transaction tests.
xcodebuild -jobs "${XCODEBUILD_JOBS:-1}" -project HangulStudy.xcodeproj -scheme HangulStudy-DeviceUI \
  -configuration Release -destination "$TEST_DESTINATION" CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES \
  -parallel-testing-enabled NO \
  -only-testing:HangulStudyUITests/StudyJourneyTests/test11SearchSubmitDismissesKeyboardWithoutClearingResults test
# A clean Simulator must bind the test host to the local storefront in
# its own process. This setup performs no purchase or catalog lookup.
# Fail immediately if the fixture cannot be installed, then run every test.
xcodebuild -jobs "${XCODEBUILD_JOBS:-1}" -project HangulStudy.xcodeproj -scheme HangulStudy \
  -configuration Debug -destination "$TEST_DESTINATION" CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES -parallel-testing-enabled NO \
  -only-testing:HangulStudyTests/StoreKitPurchaseTests/testLocalStorefrontConfiguration test
xcodebuild -jobs "${XCODEBUILD_JOBS:-1}" -project HangulStudy.xcodeproj -scheme HangulStudy \
  -configuration Debug -destination "$TEST_DESTINATION" CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES -parallel-testing-enabled NO test
