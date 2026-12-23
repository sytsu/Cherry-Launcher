#!/bin/bash
# run.sh <device type> <runtime version prefix>: open every screen, save shots/*.png
D=/tmp/tour; rm -rf $D; mkdir -p $D shots; HERE=$(pwd)
RT=$(xcrun simctl list runtimes -j | python3 -c "import json,sys; print([r['identifier'] for r in json.load(sys.stdin)['runtimes'] if r['platform']=='iOS' and r['version'].startswith('$2')][-1])")
U=$(xcrun simctl create tour "$1" $RT) || exit 1; echo "$1 $RT $U"
xcrun simctl boot $U; time xcrun simctl bootstatus $U >/dev/null
xcrun simctl install $U AngelAuraAmethyst.app || exit 1
SIMCTL_CHILD_TOUR_DIR=$D SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=$HERE/tour.dylib xcrun simctl launch --stdout=$HERE/shots/out.txt --stderr=$HERE/shots/err.txt $U com.air-devs.air
END=$((SECONDS+420)); while [ $SECONDS -lt $END ] && [ ! -e $D/finished ]; do
  for w in $D/*.want; do [ -e "$w" ] || continue; xcrun simctl io $U screenshot shots/$(basename "$w" .want).png >/dev/null 2>&1; rm "$w"; done; sleep 0.3; done
cp $D/tour.log shots/; cp ~/Library/Logs/DiagnosticReports/*Amethyst* shots/ 2>/dev/null
sips -Z 900 shots/*.png >/dev/null; cat shots/tour.log; [ -e $D/finished ]
