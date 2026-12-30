#!/bin/bash
# Pause menu shows the dimmed game behind it, as in CS 1.6
sed -i 's/CVAR_DEFINE_AUTO( ui_renderworld, "0"/CVAR_DEFINE_AUTO( ui_renderworld, "1"/' xash3d-fwgs/engine/client/cl_main.c
grep -q 'ui_renderworld, "1"' xash3d-fwgs/engine/client/cl_main.c && echo "ok see-through pause menu" || echo "WARN zz-pause: setting not found"
