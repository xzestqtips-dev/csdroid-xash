#!/bin/bash
# Kill fade (separate patch). Run from the directory holding cs16-client/, after patch.sh.
# Port of the "Blue Kill Fade" AMX Mod X plugin: when you kill someone, the screen flashes a colour
# for about half a second. It is done in the client, so it needs no server plugin.
#   cl_killfade 0/1            on / off (default 0)
#   cl_killfade_color "R G B"  colour, default "0 0 180" (blue)
#   cl_killfade_alpha 0..255   strength, default 75 (about 29%)
python3 - <<'PY'
d = "cs16-client/cl_dll/death.cpp"
v = "cs16-client/cl_dll/view.cpp"
s = open(d).read()
if "cl_killfade" in s:
    raise SystemExit(0)

def need(src, a, name):
    if src.count(a) != 1:
        raise SystemExit("kill-fade: anchor not found (%s)" % name)

# 1. the effect, placed above the death message handler
a = "int CHudDeathNotice :: MsgFunc_DeathMsg( const char *pszName, int iSize, void *pbuf )\n"
need(s, a, "MsgFunc_DeathMsg")
s = s.replace(a, r'''// CS-Droid: kill fade. Same timing as the plugin: 0.25 s at full strength, then 0.25 s fading out.
static void CSD_KillFade( int killer, int victim )
{
	static cvar_t *on = NULL, *color, *alpha;

	if( !on )
	{
		on = gEngfuncs.pfnGetCvarPointer( "cl_killfade" );
		color = gEngfuncs.pfnGetCvarPointer( "cl_killfade_color" );
		alpha = gEngfuncs.pfnGetCvarPointer( "cl_killfade_alpha" );
	}

	if( !on || !on->value || killer == victim || killer < 1 || killer > MAX_PLAYERS )
		return;
	if( !g_PlayerInfoList[killer].thisplayer || gHUD.m_Health.m_iHealth <= 0 )
		return;

	int r = 0, g = 0, b = 180;
	sscanf( color->string, "%d %d %d", &r, &g, &b );

	screenfade_t sf;
	memset( &sf, 0, sizeof( sf ));
	sf.fader = (byte)bound( 0, r, 255 );
	sf.fadeg = (byte)bound( 0, g, 255 );
	sf.fadeb = (byte)bound( 0, b, 255 );
	sf.fadealpha = (byte)bound( 0, (int)alpha->value, 255 );
	sf.fadeFlags = 0; // fade in: starts at the colour, holds, then clears
	if( !sf.fadealpha )
		return;

	const float duration = 0.25f, hold = 0.25f;
	sf.fadeSpeed = (float)sf.fadealpha / duration;
	sf.fadeReset = hold + gEngfuncs.GetClientTime();
	sf.fadeEnd = duration + sf.fadeReset;
	gEngfuncs.pfnSetScreenFade( &sf );
}

''' + a, 1)

# 2. call it once per kill message
b = "\t// Play kill sound\n"
need(s, b, "Play kill sound")
s = s.replace(b, "\tCSD_KillFade( killer, victim );\n\n" + b, 1)
if '#include "screenfade.h"' not in s:
    i = s.index('#include "hud.h"\n') + len('#include "hud.h"\n')
    s = s[:i] + '#include "screenfade.h"\n' + s[i:]
open(d, "w").write(s)

# 3. settings, registered at client start so a saved value is not reset
t = open(v).read()
c = "\tscr_ofsx\t\t\t= gEngfuncs.pfnRegisterVariable"
need(t, c, "scr_ofsx")
t = t.replace(c, '\tgEngfuncs.pfnRegisterVariable( "cl_killfade", "0", FCVAR_ARCHIVE );\n'
                 '\tgEngfuncs.pfnRegisterVariable( "cl_killfade_color", "0 0 180", FCVAR_ARCHIVE );\n'
                 '\tgEngfuncs.pfnRegisterVariable( "cl_killfade_alpha", "75", FCVAR_ARCHIVE );\n' + c, 1)
open(v, "w").write(t)
print("ok kill fade")
PY

python3 overlay/kill_assist.py

python3 overlay/auto_switch.py

python3 overlay/spec_small.py
