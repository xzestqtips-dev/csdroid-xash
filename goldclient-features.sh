#!/bin/bash
# GoldClient-style features (separate from patch.sh). Run from the directory that holds
# xash3d-fwgs/ and cs16-client/, after patch.sh. Reimplemented from the public changelog.
#   hud_radar_mapscale_dynamic 0/1, hud_radar_mapscale_dynamic_min  - radar zooms to fit everyone
#   viewmodel_retract 0/1        - weapon pulls back when you stand close to a wall
#   cl_bobamt_vert, cl_bobamt_lat - weapon bob strength up/down and side tilt (default 1.0)
#   hud_draw_only_deathnotices 0/1 - hide the whole HUD except the kill feed
#   hud_saytext_gap              - extra pixels between chat lines (default 0)
# A step whose anchor is not found is skipped with a WARN line instead of failing the build.
python3 - <<'PY'
import os
C = "cs16-client/cl_dll/"
def edit(path, pairs, tag):
    p = C + path
    s = open(p).read()
    if tag in s:
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print("WARN goldclient-features: skipped %s (anchor not found in %s)" % (tag, path))
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(p, "w").write(s)
    print("ok", tag)

# cvars
edit("hud.cpp", [(
 '\tCVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );',
 '\tCVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );\n'
 '\t// CS-Droid: GoldClient-style cvars\n'
 '\tCVAR_CREATE( "hud_radar_mapscale_dynamic", "0", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "hud_radar_mapscale_dynamic_min", "0.35", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "viewmodel_retract", "0", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "cl_bobamt_vert", "1", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "cl_bobamt_lat", "1", FCVAR_ARCHIVE );\n'
 '\tCVAR_CREATE( "hud_draw_only_deathnotices", "0", 0 );\n'
 '\tCVAR_CREATE( "hud_saytext_gap", "0", FCVAR_ARCHIVE );')],
 "CS-Droid: GoldClient-style cvars")

# weapon bob strength
edit("view.cpp", [(
 '\tview->origin[2] += bob;\n\n\t// throw in a little tilt.\n\tview->angles[YAW]   -= bob * 0.5;\n\tview->angles[ROLL]  -= bob * 1;\n\tview->angles[PITCH] -= bob * 0.3;\n',
 '\t{ // CS-Droid: cl_bobamt_vert / cl_bobamt_lat\n'
 '\t\tstatic cvar_t *bv = gEngfuncs.pfnGetCvarPointer( "cl_bobamt_vert" );\n'
 '\t\tstatic cvar_t *bl = gEngfuncs.pfnGetCvarPointer( "cl_bobamt_lat" );\n'
 '\t\tfloat vert = bv ? bv->value : 1.0f, lat = bl ? bl->value : 1.0f;\n'
 '\t\tview->origin[2] += bob * vert;\n\n\t\t// throw in a little tilt.\n'
 '\t\tview->angles[YAW]   -= bob * 0.5 * lat;\n\t\tview->angles[ROLL]  -= bob * 1 * lat;\n\t\tview->angles[PITCH] -= bob * 0.3 * lat;\n\t}\n')],
 "cl_bobamt_vert / cl_bobamt_lat")

# weapon retract near walls (after the viewmodel_offset block)
edit("view.cpp", [(
 '\t\t\tview->origin[k] += pparams->right[k] * ox + pparams->forward[k] * oy + pparams->up[k] * oz;\n\t}\n',
 '\t\t\tview->origin[k] += pparams->right[k] * ox + pparams->forward[k] * oy + pparams->up[k] * oz;\n\t}\n\n'
 '\t// CS-Droid: viewmodel_retract - pull the weapon back (and down a little) when close to a wall\n'
 '\t{\n'
 '\t\tstatic cvar_t *cr = gEngfuncs.pfnGetCvarPointer( "viewmodel_retract" );\n'
 '\t\tif( cr && cr->value > 0.0f && pparams->health > 0 )\n'
 '\t\t{\n'
 '\t\t\tconst float reach = 28.0f;\n'
 '\t\t\tVector start = pparams->vieworg, end = pparams->vieworg + pparams->forward * reach;\n'
 '\t\t\tpmtrace_t tr;\n'
 '\t\t\tgEngfuncs.pEventAPI->EV_SetUpPlayerPrediction( false, true );\n'
 '\t\t\tgEngfuncs.pEventAPI->EV_PushPMStates();\n'
 '\t\t\tgEngfuncs.pEventAPI->EV_SetSolidPlayers( -1 );\n'
 '\t\t\tgEngfuncs.pEventAPI->EV_SetTraceHull( 2 );\n'
 '\t\t\tgEngfuncs.pEventAPI->EV_PlayerTrace( start, end, PM_WORLD_ONLY, -1, &tr );\n'
 '\t\t\tgEngfuncs.pEventAPI->EV_PopPMStates();\n'
 '\t\t\tif( tr.fraction < 1.0f )\n'
 '\t\t\t{\n'
 '\t\t\t\tfloat push = ( 1.0f - tr.fraction ) * 10.0f;\n'
 '\t\t\t\tfor( int k = 0; k < 3; k++ )\n'
 '\t\t\t\t\tview->origin[k] -= pparams->forward[k] * push;\n'
 '\t\t\t\tview->origin[2] -= push * 0.3f;\n'
 '\t\t\t}\n'
 '\t\t}\n'
 '\t}\n')],
 "viewmodel_retract - pull the weapon back")

# only kill feed
edit("hud_redraw.cpp", [(
 '\t\t\t\tpList->p->Draw( flTime );\n',
 '\t\t\t\t{ // CS-Droid: hud_draw_only_deathnotices\n'
 '\t\t\t\t\tstatic cvar_t *od = gEngfuncs.pfnGetCvarPointer( "hud_draw_only_deathnotices" );\n'
 '\t\t\t\t\tif( od && od->value && pList->p != &m_DeathNotice )\n'
 '\t\t\t\t\t\tcontinue;\n'
 '\t\t\t\t}\n'
 '\t\t\t\tpList->p->Draw( flTime );\n')],
 "hud_draw_only_deathnotices")

# chat line gap
edit("saytext.cpp", [(
 '\t\ty += line_height;\n\t}\n\t\n\treturn 1;',
 '\t\t{ // CS-Droid: hud_saytext_gap\n'
 '\t\t\tstatic cvar_t *gp = gEngfuncs.pfnGetCvarPointer( "hud_saytext_gap" );\n'
 '\t\t\ty += line_height + ( gp ? (int)gp->value : 0 );\n'
 '\t\t}\n\t}\n\t\n\treturn 1;')],
 "hud_saytext_gap")

# dynamic radar zoom
edit("hud/radar.cpp", [
 ('int CHudRadar::Draw(float flTime)\n{',
  '// CS-Droid: radar scale, recomputed every frame in Draw (hud_radar_mapscale_dynamic)\nstatic float g_csd_radar_scale = 32.0f;\n\nint CHudRadar::Draw(float flTime)\n{'),
 ('Vector CHudRadar::WorldToRadar(const Vector vPlayerOrigin, const Vector vObjectOrigin, const Vector vAngles  )\n{\n\tVector2D diff = vObjectOrigin.Make2D() - vPlayerOrigin.Make2D();\n\tconst float RADAR_SCALE = 32.0f;\n',
  'Vector CHudRadar::WorldToRadar(const Vector vPlayerOrigin, const Vector vObjectOrigin, const Vector vAngles  )\n{\n\tVector2D diff = vObjectOrigin.Make2D() - vPlayerOrigin.Make2D();\n\tconst float RADAR_SCALE = g_csd_radar_scale;\n'),
 ('\tif( cl_radartype->value )\n\t{\n\t\tSPR_Set(m_hRadarOpaque.spr, 200, 200, 200);\n',
  ''
  '\t{ // CS-Droid: zoom the radar so the farthest teammate / bomb / hostage still fits\n'
  '\t\tstatic cvar_t *dyn = gEngfuncs.pfnGetCvarPointer( "hud_radar_mapscale_dynamic" );\n'
  '\t\tstatic cvar_t *dmin = gEngfuncs.pfnGetCvarPointer( "hud_radar_mapscale_dynamic_min" );\n'
  '\t\tg_csd_radar_scale = 32.0f;\n'
  '\t\tif( dyn && dyn->value > 0.0f )\n'
  '\t\t{\n'
  '\t\t\tfloat farthest = 0.0f;\n'
  '\t\t\tconst Vector me = gHUD.m_vecOrigin;\n'
  '\t\t\tfor( int i = 0; i < 33; i++ )\n'
  '\t\t\t{\n'
  '\t\t\t\tif( i == gHUD.m_Scoreboard.m_iPlayerNum || g_PlayerExtraInfo[i].dead || g_PlayerExtraInfo[i].teamnumber != iTeamNumber )\n'
  '\t\t\t\t\tcontinue;\n'
  '\t\t\t\tfarthest = max( farthest, ( g_PlayerExtraInfo[i].origin.Make2D() - me.Make2D() ).Length() );\n'
  '\t\t\t}\n'
  '\t\t\tif( iTeamNumber == TEAM_TERRORIST && !g_PlayerExtraInfo[33].dead && g_PlayerExtraInfo[33].radarflashes )\n'
  '\t\t\t\tfarthest = max( farthest, ( g_PlayerExtraInfo[33].origin.Make2D() - me.Make2D() ).Length() );\n'
  '\t\t\tif( iTeamNumber == TEAM_CT )\n'
  '\t\t\t\tfor( int i = 1; i <= MAX_HOSTAGES; i++ )\n'
  '\t\t\t\t\tif( g_HostageInfo[i].radarflashes )\n'
  '\t\t\t\t\t\tfarthest = max( farthest, ( Vector( g_HostageInfo[i].origin ).Make2D() - me.Make2D() ).Length() );\n'
  '\t\t\tfloat minscale = 32.0f * ( dmin ? max( dmin->value, 0.01f ) : 0.35f );\n'
  '\t\t\tg_csd_radar_scale = max( farthest / ( iMaxRadius - 2 ), minscale );\n'
  '\t\t}\n'
  '\t}\n\n\tif( cl_radartype->value )\n\t{\n\t\tSPR_Set(m_hRadarOpaque.spr, 200, 200, 200);\n'),
 ], "CS-Droid: radar scale")
PY

# more weapon cvars, FastDL retries and missing-file placeholders
python3 overlay/cs16_features.py
python3 overlay/hud_hide.py
python3 overlay/particle_hider.py
python3 overlay/scoreboard_cs16.py
python3 overlay/dpad_stick.py
python3 overlay/killfeed_bg.py
