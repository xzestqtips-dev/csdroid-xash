#!/bin/bash
# Damage dealt feed (separate patch). Run from the directory holding xash3d-fwgs/ and cs16-client/,
# after patch.sh. Port of the "damage dealt" HUD of the BDwR plugin for games YOU host on the phone
# (bots or LAN): the engine watches player health after every server frame, works out who caused
# the drop, and tells the local player when it was them. It cannot work on someone else's server.
#   cl_damage_dealt_popup 0/1  show "-N" under the crosshair when you hurt an enemy (default 0, saved)
#   cl_damage_popup_time N     seconds it stays (shared with cl_damage_popup, default 1.5)
# Hits within a second add up. Teammates are ignored. A kill shows in orange.
python3 - <<'PY'
def edit(p, pairs, tag):
    s = open(p).read()
    if tag in s:
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print("WARN damage-dealt: skipped %s (anchor not found in %s)" % (tag, p))
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(p, "w").write(s)
    print("ok", tag)

# ---- engine: watch health, find the attacker, tell the local client ----
edit("xash3d-fwgs/engine/server/sv_phys.c", [
 ("void SV_Physics( void )\n{\n",
  "#ifndef XASH_DEDICATED\n"
  "qboolean CL_DispatchUserMessage( const char *pszName, int iSize, void *pbuf );\n"
  "#endif\n\n"
  "// CS-Droid: damage dealt feed. After every server frame, a player whose health dropped is matched to\n"
  "// whoever last damaged them (dmg_inflictor, or its owner for grenades); if that is the local player\n"
  "// the client gets a small \"CsdDmg\" message: damage, victim index, killed.\n"
  "static void SV_CsdTrackDamage( void )\n{\n"
  "#ifndef XASH_DEDICATED\n"
  "\tstatic float prev[MAX_CLIENTS + 1];\n"
  "\tstatic float lasttime;\n"
  "\tint i;\n\n"
  "\tif( Host_IsDedicated( ))\n\t\treturn;\n\n"
  "\tif( sv.time < lasttime )\n\t\tmemset( prev, 0, sizeof( prev )); // new map\n"
  "\tlasttime = sv.time;\n\n"
  "\tfor( i = 1; i <= svs.maxclients && i <= MAX_CLIENTS; i++ )\n\t{\n"
  "\t\tedict_t *ent = SV_EdictNum( i );\n"
  "\t\tfloat was = prev[i], health;\n"
  "\t\tedict_t *src;\n\t\tsv_client_t *cl;\n\t\tint idx, dmg;\n\t\tbyte buf[3];\n\n"
  "\t\tif( !SV_IsValidEdict( ent ))\n\t\t{\n\t\t\tprev[i] = 0.0f;\n\t\t\tcontinue;\n\t\t}\n\n"
  "\t\thealth = ent->v.health;\n\t\tprev[i] = health;\n\n"
  "\t\tif( was <= 0.0f || health >= was )\n\t\t\tcontinue;\n\n"
  "\t\tsrc = ent->v.dmg_inflictor;\n"
  "\t\tif( !SV_IsValidEdict( src ))\n\t\t\tcontinue;\n"
  "\t\tidx = NUM_FOR_EDICT( src );\n"
  "\t\tif( idx > svs.maxclients && SV_IsValidEdict( src->v.owner ))\n\t\t\tidx = NUM_FOR_EDICT( src->v.owner );\n"
  "\t\tif( idx < 1 || idx > svs.maxclients || idx == i )\n\t\t\tcontinue;\n\n"
  "\t\tcl = &svs.clients[idx - 1];\n"
  "\t\tif( cl->state != cs_spawned || !NET_IsLocalAddress( cl->netchan.remote_address ))\n\t\t\tcontinue;\n\n"
  "\t\tdmg = (int)( was - ( health > 0.0f ? health : 0.0f ));\n"
  "\t\tbuf[0] = (byte)bound( 1, dmg, 255 );\n\t\tbuf[1] = (byte)i;\n\t\tbuf[2] = health <= 0.0f;\n"
  "\t\tCL_DispatchUserMessage( \"CsdDmg\", sizeof( buf ), buf );\n\t}\n"
  "#endif\n}\n\n"
  "void SV_Physics( void )\n{\n"),
 ("\tsvgame.dllFuncs.pfnStartFrame();\n", "\tsvgame.dllFuncs.pfnStartFrame();\n\tSV_CsdTrackDamage();\n"),
 ], "SV_CsdTrackDamage")

# ---- client: cvar + message handler + popup ----
edit("cs16-client/cl_dll/hud.cpp", [(
 '\tCVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );',
 '\tCVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "cl_damage_dealt_popup", "0", FCVAR_ARCHIVE );')], "cl_damage_dealt_popup")

edit("cs16-client/cl_dll/health.cpp", [
 ("int CHudHealth::Init(void)\n{\n",
  "static int CSD_MsgDmgDealt( const char *pszName, int iSize, void *pbuf );\n\nint CHudHealth::Init(void)\n{\n"),
 ("\tHOOK_MESSAGE(gHUD.m_Health, Damage);\n",
  "\tHOOK_MESSAGE(gHUD.m_Health, Damage);\n\tgEngfuncs.pfnHookUserMsg( \"CsdDmg\", CSD_MsgDmgDealt ); // CS-Droid: damage dealt feed\n"),
 ("int CHudHealth::Draw(float flTime)\n{\n",
  "// CS-Droid: cl_damage_dealt_popup - damage you deal, sent by the local server (see damage-dealt.sh)\n"
  "static float g_csd_deal_time = -100.0f;\n"
  "static int   g_csd_deal_total = 0;\n"
  "static bool  g_csd_deal_kill = false;\n\n"
  "static int CSD_MsgDmgDealt( const char *pszName, int iSize, void *pbuf )\n{\n"
  "\tstatic cvar_t *on = gEngfuncs.pfnGetCvarPointer( \"cl_damage_dealt_popup\" );\n"
  "\tconst byte *b = (const byte *)pbuf;\n"
  "\tif( iSize < 3 || !on || on->value <= 0.0f )\n\t\treturn 1;\n"
  "\tint victim = b[1];\n"
  "\tif( victim >= 1 && victim <= MAX_PLAYERS )\n\t{\n"
  "\t\tint mine = g_PlayerExtraInfo[gHUD.m_Scoreboard.m_iPlayerNum].teamnumber;\n"
  "\t\tif( mine && g_PlayerExtraInfo[victim].teamnumber == mine )\n\t\t\treturn 1; // no popups for friendly fire\n\t}\n"
  "\tif( gHUD.m_flTime - g_csd_deal_time > 1.0f )\n\t{\n\t\tg_csd_deal_total = 0;\n\t\tg_csd_deal_kill = false;\n\t}\n"
  "\tg_csd_deal_total += b[0];\n\tg_csd_deal_kill = g_csd_deal_kill || b[2];\n\tg_csd_deal_time = gHUD.m_flTime;\n\treturn 1;\n}\n\n"
  "static void CSD_DrawDealtPopup( float flTime )\n{\n"
  "\tstatic cvar_t *on = gEngfuncs.pfnGetCvarPointer( \"cl_damage_dealt_popup\" );\n"
  "\tstatic cvar_t *tm = gEngfuncs.pfnGetCvarPointer( \"cl_damage_popup_time\" );\n"
  "\tif( !on || on->value <= 0.0f || g_csd_deal_total <= 0 )\n\t\treturn;\n"
  "\tfloat life = tm ? bound( 0.3f, tm->value, 5.0f ) : 1.5f;\n"
  "\tfloat age = flTime - g_csd_deal_time;\n"
  "\tif( age < 0.0f || age > life )\n\t\treturn;\n"
  "\tfloat fade = 1.0f - age / life;\n"
  "\tchar text[16];\n\tsnprintf( text, sizeof( text ), \"-%d\", g_csd_deal_total );\n"
  "\tint x = ScreenWidth / 2 + ScreenHeight / 24;\n"
  "\tint y = ScreenHeight / 2 + ScreenHeight / 32 + (int)( age * ScreenHeight / 30 );\n"
  "\tif( g_csd_deal_kill )\n\t\tDrawUtils::DrawHudString( x, y, ScreenWidth, text, (int)( 255 * fade ), (int)( 110 * fade ), (int)( 30 * fade ));\n"
  "\telse\n\t\tDrawUtils::DrawHudString( x, y, ScreenWidth, text, (int)( 255 * fade ), (int)( 220 * fade ), (int)( 60 * fade ));\n}\n\n"
  "int CHudHealth::Draw(float flTime)\n{\n"),
 ("\t\tDrawPain( flTime );\n", "\t\tDrawPain( flTime );\n\t\tCSD_DrawDealtPopup( flTime );\n"),
 ], "CSD_MsgDmgDealt")
PY
