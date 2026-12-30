#!/bin/bash
# Reload while the fire button is still held on an empty magazine.
# Drops IN_ATTACK from the command until the reload starts, which is what lifting the finger does,
# so it works with any server. Run from the directory holding cs16-client/.
set -euo pipefail
python3 - <<'PY'
def edit(path, old, new):
    s = open(path, "rb").read()
    nl = "\r\n" if b"\r\n" in s else "\n"
    old, new = [x.replace("\n", nl).encode() for x in (old, new)]
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("hold-reload: anchor not found in " + path)
    open(path, "wb").write(s.replace(old, new))

w = "cs16-client/cl_dll/cs_wpn/cs_weapons.cpp"
a = "\t// We are not predicting the current weapon, just bow out here.\n\tif ( !pWeapon )\n"
edit(w, a, "\tif ( g_runfuncs )\n\t\tg_bCsdReleaseFire = false;\n\n" + a)

# decide after the weapon has run its frame
a = "\t// Assume that we are not going to switch weapons\n"
edit(w, a, """	// CS-Droid: hold reload
	if ( g_runfuncs && pWeapon && player.pev->deadflag == DEAD_NO )
	{
		g_bCsdReleaseFire = pWeapon->m_iClip == 0 && pWeapon->iMaxClip() != WEAPON_NOCLIP
			&& !pWeapon->m_fInReload && !( pWeapon->iFlags() & ITEM_FLAG_NOAUTORELOAD )
			&& !( pWeapon->m_iWeaponState & WPNSTATE_SHIELD_DRAWN )
			&& player.m_rgAmmo[ pWeapon->m_iPrimaryAmmoType ] > 0;
	}

""" + a)

a = "void HUD_WeaponsPostThink("
edit(w, a, "bool g_bCsdReleaseFire = false;\n\n" + a)

i = "cs16-client/cl_dll/input.cpp"
a = "\tcmd->buttons = CL_ButtonBits( 1 );\n"
edit(i, a, a + "\tif ( g_bCsdReleaseFire )\n\t\tcmd->buttons &= ~IN_ATTACK;\n")
a = "void DLLEXPORT CL_CreateMove"
edit(i, a, "extern bool g_bCsdReleaseFire;\n" + a)
print("ok hold reload")
PY
