#!/bin/bash
# No recoil animation (separate patch). Run from the directory holding xash3d-fwgs/ and cs16-client/,
# after patch.sh. New setting:  cl_norecoilanim 0/1  (default 0)
# When on, the viewmodel's firing animation is not played for guns (no kick/recoil motion of the
# weapon model). Knife swings, reloads and draws still animate. Sound, muzzle flash, tracers and
# the real recoil (aim punch, spread) are unchanged, so gameplay is the same.
# The setting is cheat-protected (FCVAR_CHEAT, bit 15): on any remote server that has sv_cheats 0 the
# engine resets it to 0 when you connect and refuses changes ("cl_norecoilanim is cheat protected").
# Offline games (singleplayer, bots, your own listen server) are not affected. It stays off after you
# leave such a server until you set it to 1 again.
python3 - <<'PY'
import glob, re

C = "cs16-client/cl_dll/"

def rd(p): return open(p).read()
def wr(p, s): open(p, "w").write(s)

# 1) cvar
p = C + "hud.cpp"
s = rd(p)
if "cl_norecoilanim" not in s:
    a = 'CVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );'
    if s.count(a) != 1:
        print("WARN no-recoil-anim: viewmodel_fov anchor not found, skipped")
        raise SystemExit
    wr(p, s.replace(a, a + '\n\tCVAR_CREATE( "cl_norecoilanim", "0", FCVAR_ARCHIVE | ( 1 << 15 )); // CS-Droid: no weapon fire animation; 1<<15 = FCVAR_CHEAT (off on servers without sv_cheats)', 1))

# 2) wrapper, defined once at the end of ammo.cpp
p = C + "ammo.cpp"
s = rd(p)
if "CSD_FireAnim" not in s:
    wr(p, s + '''

// CS-Droid: cl_norecoilanim - skip the viewmodel fire animation of guns (knife swings still play)
int HUD_GetWeapon( void );

void CSD_FireAnim( int sequence, int body )
{
    static cvar_t *noanim = NULL;

    if( !noanim )
        noanim = gEngfuncs.pfnGetCvarPointer( "cl_norecoilanim" );

    if( noanim && noanim->value > 0.0f )
    {
        if( HUD_GetWeapon() != WEAPON_KNIFE )
            return;
    }

    gEngfuncs.pEventAPI->EV_WeaponAnimation( sequence, body );
}
''')

# 3) route every fire event through the wrapper
n = 0
for f in glob.glob(C + "**/*.cpp", recursive=True):
    if f.endswith("/ammo.cpp"):
        continue
    s = rd(f)
    if "gEngfuncs.pEventAPI->EV_WeaponAnimation(" not in s or "CSD_FireAnim" in s:
        continue
    s = s.replace("gEngfuncs.pEventAPI->EV_WeaponAnimation(", "CSD_FireAnim(")
    wr(f, "void CSD_FireAnim( int sequence, int body );\n" + s)
    n += 1
print("ok no-recoil-anim: %d event files routed" % n)
PY
grep -rc "CSD_FireAnim" cs16-client/cl_dll/ammo.cpp
