#!/usr/bin/env bash
# M4A1 reload animation that sometimes doesn't play.
# The server skips sending the animation to clients that predict weapons. If the client's own
# prediction misses the reload start (stale clip or ammo count), nothing plays while the reload
# still happens. When the server reports "reload started" and the view model isn't on the
# reload sequence, start it.
set -euo pipefail
python3 - <<'PY'
p="cs16-client/cl_dll/cs_wpn/cs_weapons.cpp"
s=open(p).read()
if "CS-Droid: M4A1 reload" not in s:
    a="\t// We are not predicting the current weapon, just bow out here.\n\tif ( !pWeapon )\n\t\treturn;\n"
    assert s.count(a)==1
    s=s.replace(a,a+r'''
	// CS-Droid: M4A1 reload animation. See m4a1_reload.sh.
	{
		static bool wasReloading = false;

		if( g_runfuncs )
		{
			if( pWeapon->m_iId == WEAPON_M4A1 )
			{
				const weapon_data_t *srv = from->weapondata + WEAPON_M4A1;
				const bool reloading = srv->m_fInReload != 0;

				if( reloading && !wasReloading )
				{
					const int seq = ( srv->m_iWeaponState & WPNSTATE_M4A1_SILENCED ) ? M4A1_RELOAD : M4A1_UNSIL_RELOAD;

					if( HUD_GetWeaponAnim() != seq )
						HUD_SendWeaponAnim( seq, WEAPON_M4A1, 2, 1 );
				}

				wasReloading = reloading;
			}
			else wasReloading = false;
		}
	}
''',1)
    open(p,"w").write(s)
PY
grep -c "CS-Droid: M4A1 reload" cs16-client/cl_dll/cs_wpn/cs_weapons.cpp
