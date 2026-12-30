#!/bin/bash
# Builds BurgerBooth on your own Mac. Needs Xcode from the App Store. Result: BurgerBooth.ipa in Downloads
set -euo pipefail
X=/Applications/Xcode.app/Contents/Developer
[ -d "$X" ] || { echo "Please install Xcode from the App Store first."; exit 1; }
export DEVELOPER_DIR="$X"
xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1 || { echo "Please open Xcode once, accept the terms and let it finish, then try again."; exit 1; }
W="$(mktemp -d)"; cd "$W"
echo "Getting the code..."
curl -fsSL https://codeload.github.com/RealBurgerBaron/HazeCam/tar.gz/refs/heads/main | tar xz --strip-components 1
A=Payload/HazeCam.app; mkdir -p "$A" Net Things
echo "Building, this takes a few minutes..."
xcrun --sdk iphoneos swiftc -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -target arm64-apple-ios13.0 -swift-version 5 -O -whole-module-optimization -parse-as-library -module-name HazeCam Sources/*.swift -o "$A/HazeCam"
cp -R Resources/* "$A/"
xcrun ibtool --compile "$A/Launch.storyboardc" --minimum-deployment-target 13.0 --target-device iphone Launch.storyboard
plutil -convert binary1 "$A/Info.plist"; printf 'APPL????' > "$A/PkgInfo"
{ bash Test/see/model.sh Things ios 13.0 && cp -R Things/Things.mlmodelc "$A/"; } || echo "(without the object finder)"
{ xcrun coremlc compile Resources/Scenes.mlmodel Net --platform ios --deployment-target 13.0 && cp -R Net/Scenes.mlmodelc "$A/" && rm "$A/Scenes.mlmodel"; } || echo "(the phone will prepare the scene network)"
codesign --force --sign - "$A"
rm -f ~/Downloads/BurgerBooth.ipa; zip -qry ~/Downloads/BurgerBooth.ipa Payload
echo; echo "Done: BurgerBooth.ipa is in your Downloads. Open it with Sideloadly."
