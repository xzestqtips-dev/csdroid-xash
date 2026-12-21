#!/usr/bin/env bash
# remove the Xash3D and cs16-client version labels
set -euo pipefail
sed -i 's|if( !scr_drawversion.value )|if( 1 ) // CS-Droid: no version label|' xash3d-fwgs/engine/client/console.c
sed -i '/pfnDrawConsoleString( stringLen \* 0.05f/d' cs16-client/3rdparty/mainui_cpp/controls/BackgroundBitmap.cpp
grep -q "CS-Droid: no version label" xash3d-fwgs/engine/client/console.c
echo "version labels removed"
