# CS2-style smoke behind cl_volumetricfog (cheats only). The code is in volumetric_smoke.cpp;
# this copies it into the client and hooks it up. A changed anchor stops the build.
import shutil

C = "cs16-client/cl_dll/"
E = "xash3d-fwgs/engine/"
TAG = "CS-Droid: volumetric smoke"


def edit(path, anchor, new, decl="", every=False):
    s = open(path, errors="surrogateescape").read()
    if TAG in s:
        return
    n = s.count(anchor)
    assert n == 1 or (every and n > 1), "%s: anchor found %d times: %r" % (path, n, anchor)
    s = s.replace(anchor, new)
    open(path, "w", errors="surrogateescape").write("// %s\n%s%s" % (TAG, decl, s))


shutil.copy("overlay/volumetric_smoke.cpp", C + "volumetric_smoke.cpp")

a = "HOOK_MESSAGE( gHUD, InitHUD );"
edit(C + "hud.cpp", a, a + "\n\tCSD_SmokeInit();", "void CSD_SmokeInit();\n")

a = "\tif( !args->bparam2 ) //first explosion"
edit(C + "events/event_createsmoke.cpp", a,
     "\t// the old puffs are not made while the new smoke is on\n"
     "\tif( CSD_SmokeEnabled( ))\n\t{\n\t\tif( !args->bparam2 )\n\t\t\tCSD_SmokeSpawn( args->origin );\n\t\treturn;\n\t}\n\n" + a,
     "bool CSD_SmokeEnabled();\nbool CSD_SmokeSpawn( const float *origin );\n")

a = "gEngfuncs.pEventAPI->EV_PlayerTrace( vecShotSrc, vecEnd, 0, -1, &tr );"
edit(C + "events/ev_cs16.cpp", a, a + " CSD_SmokeBullet( vecShotSrc, tr.endpos );",
     "void CSD_SmokeBullet( const float *start, const float *end );\n", every=True)

a = "\tRenderFog();\n"
edit(C + "tri.cpp", a, a + "\tCSD_SmokeDraw();\n", "void CSD_SmokeDraw();\n")

a = "\tif ( m_pCvarDraw->value && (intermission || !(m_iHideHUDDisplay & HIDEHUD_ALL) ) )"
edit(C + "hud_redraw.cpp", a, "\tCSD_SmokeOverlay();\n\n" + a, "void CSD_SmokeOverlay();\n")

# explosions are made by the engine, so it tells the client where they are
p = E + "client/cl_tent.c"
s = open(p, errors="surrogateescape").read()
if TAG not in s:
    a = "\t\tR_Explosion( pos, modelIndex, scale, frameRate, flags );\n"
    assert s.count(a) == 1, "cl_tent.c: explosion anchor"
    s = s.replace(a, a + "\t\tif( Cmd_Exists( \"csd_smoke_blast\" )) // %s\n"
                  "\t\t\tCbuf_AddText( va( \"csd_smoke_blast %%f %%f %%f\\n\", pos[0], pos[1], pos[2] ));\n" % TAG)
    open(p, "w", errors="surrogateescape").write(s)

print("volumetric smoke ok")
