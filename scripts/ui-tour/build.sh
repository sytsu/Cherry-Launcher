#!/bin/bash
# Build the device app, then retag it for the arm64 Simulator. Output: tour-out/AngelAuraAmethyst.app and tour.dylib
set -e
R=$(pwd); S=$R/Natives; B=$R/tour-build; T=$R/tour-out; O=$T/AngelAuraAmethyst.app; mkdir -p $B $O/Frameworks
(cd $B && cmake -DCMAKE_BUILD_TYPE=Debug -DCMAKE_CROSSCOMPILING=true -DCMAKE_SYSTEM_NAME=Darwin -DCMAKE_SYSTEM_PROCESSOR=aarch64 -DCMAKE_OSX_SYSROOT="$(xcrun --sdk iphoneos --show-sdk-path)" -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DCMAKE_C_FLAGS="-arch arm64" -DCONFIG_BRANCH=main -DCONFIG_COMMIT=tour -DCONFIG_RELEASE=0 -DAME_RENDERER_GAP_VGPU=0 $S >/dev/null && make -j4 AngelAuraAmethyst 2>&1 | grep -E 'error:|Built target' )
cp $B/AngelAuraAmethyst.app/AngelAuraAmethyst $S/Info.plist $O/
rsync -a --exclude Frameworks $S/resources/ $O/; rsync -a $S/ModLoaderIcons $O/; cp $B/libAFNetworking.dylib $O/Frameworks/
for f in AltKit CAltKit UnzipKit; do rsync -a $S/resources/Frameworks/$f.framework $O/Frameworks/; done
xcrun actool $S/Assets.xcassets --compile $O --platform iphonesimulator --minimum-deployment-target 14.0 --app-icon AppIcon-Light --output-partial-info-plist /dev/null >/dev/null
for m in $O/AngelAuraAmethyst $O/Frameworks/libAFNetworking.dylib $O/Frameworks/AltKit.framework/AltKit $O/Frameworks/CAltKit.framework/CAltKit $O/Frameworks/UnzipKit.framework/UnzipKit; do
  lipo -archs $m; [ "$(lipo -archs $m)" = arm64 ] || lipo $m -thin arm64 -output $m
  xcrun vtool -set-build-version 7 14.0 26.0 -replace -output $m $m; codesign -f -s - $m; done
codesign -f -s - $O
xcrun --sdk iphonesimulator clang -target arm64-apple-ios14.0-simulator -dynamiclib -fobjc-arc -w -framework UIKit -framework Foundation $R/scripts/ui-tour/tour.m -o $T/tour.dylib
codesign -f -s - $T/tour.dylib; (cd $T && zip -qry app.zip AngelAuraAmethyst.app tour.dylib)
