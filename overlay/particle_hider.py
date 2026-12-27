# Particle hider: cl_hide_* console settings that switch single effects off.
# The settings are cheat protected (FCVAR_CHEAT, 1 << 15): on a remote server with sv_cheats 0 the
# engine resets them to 0 when you connect, so they only work offline, on your own server, or where
# sv_cheats is on. Grenade effects (smoke grenade, HE explosion, flash) are never touched.
# A step whose anchor is missing is skipped with a WARN line instead of failing the build.
import re

def rd(p):
    return open(p, errors="surrogateescape").read()

def wr(p, s):
    open(p, "w", errors="surrogateescape").write(s)

def edit(path, pairs, tag, count=1):
    try:
        s = rd(path)
    except OSError:
        print("WARN particle-hider: skipped %s (no %s)" % (tag, path))
        return
    if tag in s:
        return
    for a, b in pairs:
        if s.count(a) < 1:
            print("WARN particle-hider: skipped %s (anchor not found in %s)" % (tag, path))
            return
    for a, b in pairs:
        s = s.replace(a, b)
    wr(path, s)
    print("ok", tag)

C = "cs16-client/cl_dll/"
E = "xash3d-fwgs/engine/"
CHEAT = "FCVAR_ARCHIVE | ( 1 << 15 )"
DECL = "int CSD_HideFx( int which ); /* CS-Droid: particle hider */\n"

# ---- the client settings
names = ["cl_hide_muzzleflash", "cl_hide_muzzlesmoke", "cl_hide_sparks", "cl_hide_wallpuffs", "cl_hide_shells"]
edit(C + "hud.cpp", [(
 '\tCVAR_CREATE( "cl_minviewmodel", "0", FCVAR_ARCHIVE );',
 '\tCVAR_CREATE( "cl_minviewmodel", "0", FCVAR_ARCHIVE );\n\t/* CS-Droid: particle hider, cheat protected */\n' +
 "".join('\tCVAR_CREATE( "%s", "0", %s );\n' % (n, CHEAT) for n in names).rstrip("\n"))],
 "CS-Droid: particle hider, cheat protected")

# ---- one helper, defined once at the end of ammo.cpp
try:
    s = rd(C + "ammo.cpp")
    if "CSD_HideFx" not in s:
        wr(C + "ammo.cpp", s + '''

/* CS-Droid: particle hider - 0 muzzle flash, 1 muzzle smoke, 2 sparks, 3 wall puffs, 4 shells */
int CSD_HideFx( int which )
{
	static const char *names[5] = { "cl_hide_muzzleflash", "cl_hide_muzzlesmoke", "cl_hide_sparks", "cl_hide_wallpuffs", "cl_hide_shells" };
	static cvar_t *cv[5];

	if( which < 0 || which > 4 )
		return 0;

	if( !cv[which] )
		cv[which] = gEngfuncs.pfnGetCvarPointer( names[which] );

	return cv[which] && cv[which]->value > 0.0f;
}
''')
        print("ok CSD_HideFx")
except OSError:
    print("WARN particle-hider: no ammo.cpp")

def hide(n):
    return "if( !CSD_HideFx( %d )) " % n

# ---- weapon effects (grenade events are not touched: event_createsmoke.cpp, event_createexplo.cpp)
def prepend(path, s):
    return DECL + s

p = C + "entity.cpp"
try:
    s = rd(p)
    if "CSD_HideFx" not in s:
        n1 = s.count("gEngfuncs.pEfxAPI->R_MuzzleFlash(")
        n2 = s.count("gEngfuncs.pEfxAPI->R_SparkEffect(")
        a = "if( gHUD.cl_gunsmoke->value && EV_IsLocal( entity->index ))"
        if n1 < 1 or n2 < 1 or s.count(a) != 1:
            print("WARN particle-hider: skipped entity.cpp (anchors changed)")
        else:
            s = s.replace("gEngfuncs.pEfxAPI->R_MuzzleFlash(", hide(0) + "gEngfuncs.pEfxAPI->R_MuzzleFlash(")
            s = s.replace("gEngfuncs.pEfxAPI->R_SparkEffect(", hide(2) + "gEngfuncs.pEfxAPI->R_SparkEffect(")
            s = s.replace(a, "if( gHUD.cl_gunsmoke->value && !CSD_HideFx( 1 ) && EV_IsLocal( entity->index ))")
            wr(p, DECL + s)
            print("ok entity.cpp: %d muzzle flashes, %d spark effects, gun smoke" % (n1, n2))
except OSError:
    print("WARN particle-hider: no entity.cpp")

p = C + "events/ev_cs16.cpp"
try:
    s = rd(p)
    if "CSD_HideFx" not in s:
        a1 = "gEngfuncs.pEfxAPI->R_BulletImpactParticles( pTrace->endpos );"
        a2 = "gEngfuncs.pEfxAPI->R_StreakSplash("
        a3 = "if( gHUD.cl_weapon_wallpuff->value && bCreateWallPuff )"
        if s.count(a1) != 1 or s.count(a2) != 1 or s.count(a3) != 1:
            print("WARN particle-hider: skipped ev_cs16.cpp (anchors changed)")
        else:
            s = s.replace(a1, hide(2) + a1).replace(a2, hide(2) + a2)
            s = s.replace(a3, "if( gHUD.cl_weapon_wallpuff->value && bCreateWallPuff && !CSD_HideFx( 3 ))")
            wr(p, DECL + s)
            print("ok ev_cs16.cpp")
except OSError:
    print("WARN particle-hider: no ev_cs16.cpp")

edit(C + "include/eventscripts.h", [(
 "inline void EV_EjectBrass( float *origin, float *velocity, float rotation, int model, int soundtype, float life = 2.5f )\n{\n",
 "int CSD_HideFx( int which ); /* CS-Droid: particle hider */\n\n"
 "inline void EV_EjectBrass( float *origin, float *velocity, float rotation, int model, int soundtype, float life = 2.5f )\n{\n"
 "\tif( CSD_HideFx( 4 ))\n\t\treturn;\n\n")],
 "CS-Droid: particle hider")

# ---- blood is made by the engine (server messages), so it is hidden there
edit(E + "client/cl_tent.c", [
 ("void CL_InitTempEnts( void )\n{\n",
  "/* CS-Droid: particle hider - blood. Cheat protected like the client settings. */\n"
  'static CVAR_DEFINE_AUTO( cl_hide_blood, "0", FCVAR_ARCHIVE | FCVAR_CHEAT, "hide blood particles (needs sv_cheats on remote servers)" );\n\n'
  "void CL_InitTempEnts( void )\n{\n\tCvar_RegisterVariable( &cl_hide_blood );\n"),
 ("\t\tif( type == TE_BLOOD ) R_Blood( pos, pos2, color, count );\n\t\telse R_BloodStream( pos, pos2, color, count );\n",
  "\t\tif( cl_hide_blood.value ) break;\n\t\tif( type == TE_BLOOD ) R_Blood( pos, pos2, color, count );\n\t\telse R_BloodStream( pos, pos2, color, count );\n"),
 ("\t\tR_BloodSprite( pos, color, modelIndex, decalIndex, scale );\n",
  "\t\tif( cl_hide_blood.value ) break;\n\t\tR_BloodSprite( pos, color, modelIndex, decalIndex, scale );\n"),
 ], "CS-Droid: particle hider - blood")
