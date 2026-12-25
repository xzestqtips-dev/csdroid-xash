#!/bin/bash
# Reload animation fix (separate patch). Run from the directory holding cs16-client/, after patch.sh.
# The client forces its viewmodel animation to match the server's whenever the two differ. While you
# are predicting a reload the server's state is still "idle" for a ping or two, so that rule replaced
# the reload animation with idle and only brought it back (restarted) when the server caught up. That
# looks like a reload animation that sometimes does not show. This skips the forced sync while the
# predicted weapon is mid-reload; everywhere else the sync is unchanged.
python3 - <<'PY'
p = "cs16-client/cl_dll/cs_wpn/cs_weapons.cpp"
s = open(p).read()
if "CS-Droid: reload anim" in s:
    raise SystemExit(0)
a = "\tif ( g_runfuncs && ( HUD_GetWeaponAnim() != to->client.weaponanim ) )\n"
if s.count(a) != 1:
    print("WARN reload-anim-fix: skipped (anchor not found)")
    raise SystemExit(0)
s = s.replace(a, "\t// CS-Droid: reload anim - don't overwrite a predicted reload with the server's older state\n"
    "\tif ( g_runfuncs && !( pWeapon && pWeapon->m_fInReload ) && ( HUD_GetWeaponAnim() != to->client.weaponanim ) )\n", 1)
open(p, "w").write(s)
print("ok reload anim fix")
PY
