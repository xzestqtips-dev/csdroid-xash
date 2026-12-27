#!/bin/bash
# Quiet console (separate from patch.sh). Run from the directory that holds xash3d-fwgs/ and
# cs16-client/ (after patch.sh). Hides the startup spam: "Unknown command", "is read-only",
# "is cheat protected", the "execing ..." lines and the mainui localize warning.
# Only until the first frame is drawn, so commands you type later still print their errors.
python3 - <<'PY'
def edit(p, pairs):
    s = open(p).read()
    if "CS-Droid: quiet" in s:
        return
    for a, b in pairs:
        assert s.count(a) == 1, (p, a[:50])
        s = s.replace(a, b, 1)
    open(p, "w").write(s)

Q = "if( host.framecount > 0 ) /* CS-Droid: quiet startup */ "
edit("xash3d-fwgs/engine/common/cmd.c", [
    ('\t\tCon_Printf( S_WARN "Unknown command', '\t\t' + Q + 'Con_Printf( S_WARN "Unknown command'),
    ('\tCon_Printf( "execing " S_GREEN', '\t' + Q + 'Con_Printf( "execing " S_GREEN'),
])
edit("xash3d-fwgs/engine/common/cvar.c", [
    ('\t\tCon_Printf( "%s is read-only.\\n"', '\t\t' + Q + 'Con_Printf( "%s is read-only.\\n"'),
    ('\t\tCon_Printf( "%s is cheat protected.\\n"', '\t\t' + Q + 'Con_Printf( "%s is cheat protected.\\n"'),
])
edit("cs16-client/3rdparty/mainui_cpp/MenuStrings.cpp", [
    ('\t\tCon_Printf( "Localize_AddToDict( %s ): couldn\'t open file.', '\t\tif( 0 /* CS-Droid: quiet */ ) Con_Printf( "Localize_AddToDict( %s ): couldn\'t open file.'),
])
PY
grep -c "CS-Droid: quiet" xash3d-fwgs/engine/common/cmd.c xash3d-fwgs/engine/common/cvar.c cs16-client/3rdparty/mainui_cpp/MenuStrings.cpp

python3 overlay/touch_backup.py
