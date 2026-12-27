#!/bin/bash
# No recoil animation (separate patch). Run from the directory holding xash3d-fwgs/ and cs16-client/,
# after patch.sh. New setting:  cl_norecoilanim 0/1  (default 0)
# When on, the viewmodel's firing animation is not played for guns (no kick/recoil motion of the
# weapon model). Knife swings, reloads and draws still animate. Sound, tracers and the real recoil
# (aim punch, spread) are unchanged, so gameplay is the same. The muzzle flash is an event inside the
# fire animation, so it is spawned here by hand (same sprite/size/attachment the animation would use).
# It is a plain saved setting and works on every server, with no sv_cheats needed.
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
    wr(p, s.replace(a, a + '\n\tCVAR_CREATE( "cl_norecoilanim", "0", FCVAR_ARCHIVE ); // CS-Droid: no weapon fire animation', 1))

# 2) wrapper, defined once at the end of ammo.cpp
p = C + "ammo.cpp"
s = rd(p)
if "CSD_FireAnim" not in s:
    wr(p, s + '''

// CS-Droid: cl_norecoilanim - skip the viewmodel fire animation of guns (knife swings still play)
#include "studio.h"
#include "r_studioint.h"
extern engine_studio_api_t IEngineStudio;

int HUD_GetWeapon( void );

// The muzzle flash is an event (5001/5011/5021/5031) inside the fire sequence, handled by
// HUD_StudioEvent. When the sequence is skipped, spawn the same flashes here, once per attachment.
static void CSD_FireFlash( int sequence )
{
    cl_entity_t *vm = gEngfuncs.GetViewModel();

    if( !vm || !vm->model )
        return;

    studiohdr_t *hdr = (studiohdr_t *)IEngineStudio.Mod_Extradata( vm->model );

    if( !hdr || sequence < 0 || sequence >= hdr->numseq )
        return;

    mstudioseqdesc_t *seq = (mstudioseqdesc_t *)( (byte *)hdr + hdr->seqindex ) + sequence;
    mstudioevent_t *ev = (mstudioevent_t *)( (byte *)hdr + seq->eventindex );
    int done = 0;

    for( int i = 0; i < seq->numevents; i++ )
    {
        int e = ev[i].event;

        if( e != 5001 && e != 5011 && e != 5021 && e != 5031 )
            continue;

        int att = ( e - 5001 ) / 10;

        if( done & ( 1 << att ))
            continue;

        done |= 1 << att;
        gEngfuncs.pEfxAPI->R_MuzzleFlash( (float *)&vm->attachment[att], atoi( ev[i].options ));
    }
}

void CSD_FireAnim( int sequence, int body )
{
    static cvar_t *noanim = NULL;

    if( !noanim )
        noanim = gEngfuncs.pfnGetCvarPointer( "cl_norecoilanim" );

    if( noanim && noanim->value > 0.0f )
    {
        if( HUD_GetWeapon() != WEAPON_KNIFE )
        {
            CSD_FireFlash( sequence );
            return;
        }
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
