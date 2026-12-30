#!/bin/bash
# Numbers taken from GoldClient 2.5.7 (client.dll defaults / shipped config.cfg). Code is written for this repo.
#   cl_crosshair_gc 1, cl_crosshairsize 5, gap 1, thickness 0.5, color "50 250 50", usealpha 0, no dot/T/outline
#   hud_deathnotice_draw 1, hud_deathnotice_max 6, hud_deathnotice_gap 8 (pixels at 720p, with feed background)
#   hud_radar_square / shownames / showhealth 0, fgcolor "0 0 0 220", shapecolor "158 158 158"
#   hud_deathnotice_style 3 (2 = outline on your rows only, 0 and 1 = classic), outlinethickness 3, fade 1
#   hud_speedometer 0, hud_speedometer_x -1, hud_speedometer_y -1
#   viewmodel_shift 1, viewmodel_shift_right_amt 0.75, cl_bob_lower_amt 6
# radar-map.sh rewrites the round radar, so it has to run before the radar edits below
[ -f radar-map.sh ] && bash radar-map.sh
python3 - <<'PY'
import re
C = "cs16-client/cl_dll/"
def edit(path, pairs, tag):
    p = C + path
    s = open(p).read()
    if tag in s:
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print("WARN goldclient-defaults: skipped %s (anchor %r in %s)" % (tag, a[:50], path))
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(p, "w").write(s)
    print("ok", tag)

# GoldClient defaults for cvars that already exist
import glob
want = {"viewmodel_shift": "1", "viewmodel_shift_right_amt": "0.75", "cl_bob_lower_amt": "6"}
done = set()
for p in glob.glob(C + "**/*.cpp", recursive=True):
    s = old = open(p).read()
    for name, val in want.items():
        s, n = re.subn(r'(CVAR_CREATE\s*\(\s*"%s"\s*,\s*")[^"]*(")' % name, r'\g<1>%s\g<2>' % val, s)
        if n: done.add(name)
    if s != old: open(p, "w").write(s)
for name in want:
    print(("ok default " if name in done else "WARN goldclient-defaults: not found ") + name)

edit("death.cpp", [
 ('#define MAX_DEATHNOTICES\t4\n', '#define MAX_DEATHNOTICES\t16 /* CS-Droid: gc kill feed capacity */\n'),
 ('\tm_iFlags = 0;\n\n\treturn 1;',
  '\tCVAR_CREATE( "hud_deathnotice_draw", "1", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_deathnotice_max", "6", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_deathnotice_gap", "8", FCVAR_ARCHIVE );\n'
  '\tm_iFlags = 0;\n\n\treturn 1;'),
 ('\tCSD_UT_Draw( flTime );\n',
  '\tCSD_UT_Draw( flTime );\n\n'
  '\tif( !gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_draw" ))\n\t\treturn 1;\n\n'
  '\tif( csd_bg > 0.0f )\n'
  '\t\tcsd_pitch = ScreenHeight * ( 23 + bound( 0, (int)gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_gap" ), 32 )) / 720;\n'),
 ('\tif ( i == MAX_DEATHNOTICES )\n\t{ // move the rest of the list forward to make room for this item\n'
  '\t\tmemmove( rgDeathNoticeList, rgDeathNoticeList+1, sizeof(DeathNoticeItem) * MAX_DEATHNOTICES );\n'
  '\t\ti = MAX_DEATHNOTICES - 1;\n\t}\n',
  '\tconst int csd_max = bound( 1, (int)gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_max" ), MAX_DEATHNOTICES );\n'
  '\twhile( i >= csd_max )\n\t{ // drop the oldest rows\n'
  '\t\tmemmove( rgDeathNoticeList, rgDeathNoticeList+1, sizeof(DeathNoticeItem) * MAX_DEATHNOTICES );\n'
  '\t\ti--;\n\t}\n\t// a reused slot must not keep the old row\'s flags\n'
  '\tmemset( &rgDeathNoticeList[i], 0, sizeof( DeathNoticeItem ));\n'),
], "CS-Droid: gc kill feed")

edit("view.cpp", [('void V_CalcNormalRefdef', 'float g_csd_speed; /* CS-Droid: gc speed */\n\nvoid V_CalcNormalRefdef')], "CS-Droid: gc speed")
s = open(C + "view.cpp").read()
if "g_csd_speed = " not in s:
    s, n = re.subn(r'(void V_CalcNormalRefdef[^{]*\{)', r'\1\n\tg_csd_speed = sqrtf( pparams->simvel[0] * pparams->simvel[0] + pparams->simvel[1] * pparams->simvel[1] );', s, count=1)
    open(C + "view.cpp", "w").write(s)
    print("ok speed sample" if n else "WARN goldclient-defaults: speed sample")

edit("hud.cpp", [('\tCVAR_CREATE( "hud_saytext_gap", "0", FCVAR_ARCHIVE );',
  '\tCVAR_CREATE( "hud_saytext_gap", "0", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_speedometer", "0", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_speedometer_x", "-1", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_speedometer_y", "-1", FCVAR_ARCHIVE );')], '"hud_speedometer"')
edit("hud_redraw.cpp", [('\t\t\t\tpList->p->Draw( flTime );\n\t\t\t}\n\t\t}\n\t}\n',
  '\t\t\t\tpList->p->Draw( flTime );\n\t\t\t}\n\t\t}\n\n'
  '\t\t// CS-Droid: gc speedometer (-1 = default position)\n'
  '\t\tif( !intermission && gEngfuncs.pfnGetCvarFloat( "hud_speedometer" ))\n\t\t{\n'
  '\t\t\textern float g_csd_speed;\n'
  '\t\t\tchar text[16];\n'
  '\t\t\tsnprintf( text, sizeof( text ), "%d", (int)( g_csd_speed + 0.5f ));\n'
  '\t\t\tint x = (int)gEngfuncs.pfnGetCvarFloat( "hud_speedometer_x" ), y = (int)gEngfuncs.pfnGetCvarFloat( "hud_speedometer_y" );\n'
  '\t\t\tif( x < 0 ) x = ScreenWidth / 2 - 12;\n'
  '\t\t\tif( y < 0 ) y = ScreenHeight * 3 / 4;\n'
  '\t\t\tint r, g, b;\n'
  '\t\t\tDrawUtils::UnpackRGB( r, g, b, m_iDefaultHUDColor );\n'
  '\t\t\tDrawUtils::DrawHudString( x, y, ScreenWidth, text, r, g, b );\n'
  '\t\t}\n\t}\n')], "CS-Droid: gc speedometer")
for inc in ['cl_util.h', 'draw_util.h']:
    p = C + "hud_redraw.cpp"; s = open(p).read()
    if '"%s"' % inc not in s:
        open(p, "w").write(s.replace('#include "hud.h"', '#include "hud.h"\n#include "%s"' % inc, 1))

# GoldClient crosshair names drive the client's line crosshair. xhair_enable 1 still takes priority.
XH = r"""// CS-Droid: gc crosshair
static const char *const csd_xh_cvars[][2] = {
	{ "cl_crosshair_gc", "1" },  /* 0 = the old crosshair */
	{ "cl_crosshairsize", "5" }, { "cl_crosshairgap", "1" }, { "cl_crosshairthickness", "0.5" },
	{ "cl_crosshaircolor", "50 250 50" }, { "cl_crosshairalpha", "255" }, { "cl_crosshairusealpha", "0" },
	{ "cl_crosshairdot", "0" }, { "cl_crosshair_t", "0" }, { "cl_crosshair_drawoutline", "0" },
	{ "cl_crosshair_outlinethickness", "1" }, { "cl_crosshairgap_useweaponvalue", "1" },
};

static void CSD_XhairRegister( void )
{
	for( int i = 0; i < (int)( sizeof( csd_xh_cvars ) / sizeof( csd_xh_cvars[0] )); i++ )
		CVAR_CREATE( csd_xh_cvars[i][0], csd_xh_cvars[i][1], FCVAR_ARCHIVE );
}

// the options menu and adjust_crosshair still write cl_crosshair_color: pass changes on
static void CSD_XhairSyncColor( void )
{
	static char last[32];
	const char *old = gEngfuncs.pfnGetCvarString( "cl_crosshair_color" );

	if( !strcmp( last, old ))
		return;
	if( last[0] || !strcmp( gEngfuncs.pfnGetCvarString( "cl_crosshaircolor" ), "50 250 50" ))
		gEngfuncs.Cvar_Set( "cl_crosshaircolor", (char *)old );
	strncpy( last, old, sizeof( last ) - 1 );
}

"""
DRAW = """	if( g_iXash && gEngfuncs.pfnGetCvarFloat( "cl_crosshair_gc" ))
	{ // CS-Droid: gc crosshair - same drawing code, GoldClient's settings
		static cvar_t color, pad, scale;
		static char colorText[32];
		int r = 50, g = 250, b = 50, a = 255;

		CSD_XhairSyncColor();
		sscanf( gEngfuncs.pfnGetCvarString( "cl_crosshaircolor" ), "%d %d %d", &r, &g, &b );
		if( gEngfuncs.pfnGetCvarFloat( "cl_crosshairusealpha" ))
			a = (int)gEngfuncs.pfnGetCvarFloat( "cl_crosshairalpha" );
		snprintf( colorText, sizeof( colorText ), "%d %d %d %d", r, g, b, a );
		color.string = colorText;
		pad.value = gEngfuncs.pfnGetCvarFloat( "cl_crosshair_drawoutline" ) ? gEngfuncs.pfnGetCvarFloat( "cl_crosshair_outlinethickness" ) : 0.0f;
		scale.value = m_pClDynamicCrosshair->value ? 1.0f : 0.0f;

		cvar_t **slot[] = { &xhair_size, &xhair_gap, &xhair_thick, &xhair_dot, &xhair_t, &xhair_gap_useweaponvalue,
			&xhair_color, &xhair_pad, &xhair_dynamic_scale, &xhair_dynamic_move };
		cvar_t *use[] = { gEngfuncs.pfnGetCvarPointer( "cl_crosshairsize" ), gEngfuncs.pfnGetCvarPointer( "cl_crosshairgap" ),
			gEngfuncs.pfnGetCvarPointer( "cl_crosshairthickness" ), gEngfuncs.pfnGetCvarPointer( "cl_crosshairdot" ),
			gEngfuncs.pfnGetCvarPointer( "cl_crosshair_t" ), gEngfuncs.pfnGetCvarPointer( "cl_crosshairgap_useweaponvalue" ),
			&color, &pad, &scale, &scale };
		cvar_t *keep[10];

		for( int i = 0; i < 10; i++ ) { keep[i] = *slot[i]; *slot[i] = use[i]; }
		DrawCrosshair( weaponid );
		for( int i = 0; i < 10; i++ ) *slot[i] = keep[i];
		return;
	}

"""
edit("ammo.cpp", [
 ('int CHudAmmo::Init(void)\n{\n\tgHUD.AddHudElem(this);\n',
  XH + 'int CHudAmmo::Init(void)\n{\n\tgHUD.AddHudElem(this);\n\tCSD_XhairRegister();\n'),
 ('\tif ( m_bAdditive )\n\t{\n\t\tFillRGBA( WEST_XPOS', DRAW + '\tif ( m_bAdditive )\n\t{\n\t\tFillRGBA( WEST_XPOS'),
], "CS-Droid: gc crosshair")

# ---- radar: square shape, names, health ----
RH = """// CS-Droid: gc radar labels
static bool CSD_RadarSquare( void ) { return gEngfuncs.pfnGetCvarFloat( "hud_radar_square" ) != 0.0f; }

// distance from the centre to the edge in direction a, as a multiple of the radius
static float CSD_RadarEdge( float a )
{
	if( !CSD_RadarSquare( )) return 1.0f;
	float c = fabs( cos( a )), s = fabs( sin( a ));
	return 1.0f / ( c > s ? c : s );
}

static struct { int x, y, player; } csd_labels[33];
static int csd_num_labels;

static void CSD_RadarLabel( int player, int x, int y )
{
	if( csd_num_labels < 33 )
	{
		csd_labels[csd_num_labels].x = x;
		csd_labels[csd_num_labels].y = y;
		csd_labels[csd_num_labels++].player = player;
	}
}

// drawn after all the dots, so text does not disturb the drawing state
static void CSD_RadarFlushLabels( void )
{
	const bool names = gEngfuncs.pfnGetCvarFloat( "hud_radar_shownames" ) != 0.0f;
	const bool hp = gEngfuncs.pfnGetCvarFloat( "hud_radar_showhealth" ) != 0.0f;

	for( int i = 0; i < csd_num_labels && ( names || hp ); i++ )
	{
		const int p = csd_labels[i].player;
		const int health = g_PlayerExtraInfo[p].sb_health;
		char text[64] = "";

		gEngfuncs.pfnGetPlayerInfo( p, &g_PlayerInfoList[p] );
		if( names && g_PlayerInfoList[p].name )
			snprintf( text, sizeof( text ), "%.12s", g_PlayerInfoList[p].name );
		if( hp && health >= 0 )
			snprintf( text + strlen( text ), sizeof( text ) - strlen( text ), "%s%d", text[0] ? " " : "", health );
		if( !text[0] )
			continue;

		int x = csd_labels[i].x - DrawUtils::ConsoleStringLen( text ) / 2;
		DrawUtils::SetConsoleTextColor( 1.0f, 1.0f, 1.0f );
		DrawUtils::DrawConsoleString( x < 0 ? 0 : x, csd_labels[i].y + 4, text );
	}
	csd_num_labels = 0;
}

"""
edit("hud/radar.cpp", [
 ('int CHudRadar::Draw(float flTime)\n{', RH + 'int CHudRadar::Draw(float flTime)\n{\n\tcsd_num_labels = 0;'),
 # square background instead of the round sprite
 ('\t\tif( cl_radartype->value )\n\t\t{\n\t\t\tCSD_RadarColor( "hud_radar_color", 200, 200, 200,',
  '\t\tif( CSD_RadarSquare( ))\n\t\t{\n'
  '\t\t\tint fr = 0, fg = 0, fb = 0, fa = 220, er = 158, eg = 158, eb = 158;\n'
  '\t\t\tsscanf( gEngfuncs.pfnGetCvarString( "hud_radar_fgcolor" ), "%d %d %d %d", &fr, &fg, &fb, &fa );\n'
  '\t\t\tsscanf( gEngfuncs.pfnGetCvarString( "hud_radar_shapecolor" ), "%d %d %d", &er, &eg, &eb );\n'
  '\t\t\tconst int w = m_hRadarOpaque.rect.Width(), h = m_hRadarOpaque.rect.Height();\n'
  '\t\t\tgEngfuncs.pfnFillRGBABlend( g_csd_rx, g_csd_ry, w, h, fr, fg, fb, (int)( fa * alpha ));\n'
  '\t\t\tgEngfuncs.pfnFillRGBABlend( g_csd_rx, g_csd_ry, w, 1, er, eg, eb, 255 );\n'
  '\t\t\tgEngfuncs.pfnFillRGBABlend( g_csd_rx, g_csd_ry + h - 1, w, 1, er, eg, eb, 255 );\n'
  '\t\t\tgEngfuncs.pfnFillRGBABlend( g_csd_rx, g_csd_ry, 1, h, er, eg, eb, 255 );\n'
  '\t\t\tgEngfuncs.pfnFillRGBABlend( g_csd_rx + w - 1, g_csd_ry, 1, h, er, eg, eb, 255 );\n'
  '\t\t}\n\t\telse if( cl_radartype->value )\n\t\t{\n\t\t\tCSD_RadarColor( "hud_radar_color", 200, 200, 200,'),
 ('\t\tDrawZAxis( pos, r, g, b, 255 );\n\t}\n',
  '\t\tDrawZAxis( pos, r, g, b, 255 );\n\t\tCSD_RadarLabel( i, iMaxRadius + g_csd_rx + (int)pos.x, iMaxRadius + g_csd_ry + (int)pos.y );\n\t}\n'),
 ('\t\t\tDrawPlayerLocation( ( m_hRadarOpaque.rect.Height() ) + 10 + g_csd_ry );\n\t}\n',
  '\t\t\tDrawPlayerLocation( ( m_hRadarOpaque.rect.Height() ) + 10 + g_csd_ry );\n\t}\n\tCSD_RadarFlushLabels();\n'),
 ('\tfloat iRadius = min( diff.Length() / RADAR_SCALE, iMaxRadius );\n',
  '\tfloat iRadius = diff.Length() / RADAR_SCALE;\n'
  '\t{ // CS-Droid: clamp to the circle or the square\n'
  '\t\tfloat edge = iMaxRadius;\n'
  '\t\tif( CSD_RadarSquare( ))\n'
  '\t\t{\n\t\t\tfloat c = fabs( cos( flOffset )), sn = fabs( sin( flOffset ));\n\t\t\tedge /= c > sn ? c : sn;\n\t\t}\n'
  '\t\tif( iRadius > edge ) iRadius = edge;\n\t}\n'),
 # round radar (cl_radartype 2)
 ('\tif( dist <= range * 0.92f )\n', '\tif(( CSD_RadarSquare() ? fmax( fabs( fwd ), fabs( right )) : dist ) <= range * 0.92f )\n'),
 ('\t\tfloat tipx = cx + nx * R * 0.99f, tipy = cy + ny * R * 0.99f;\n',
  '\t\tconst float er = R * CSD_RadarEdge( atan2( ny, nx ));\n\t\tfloat tipx = cx + nx * er * 0.99f, tipy = cy + ny * er * 0.99f;\n'),
 ('\tDrawUtils::SetConsoleTextColor( 1.0f, 1.0f, 1.0f );' if False else '\t// you, in the centre, looking up\n',
  '\t// you, in the centre, looking up\n'),
], "CS-Droid: gc radar labels")

# shape and labels of the round radar
p = C + "hud/radar.cpp"; s = open(p).read()
if "CSD_RadarEdge( a0 )" not in s and "CS-Droid: gc radar labels" in s:
    head, tail = s.split("void CHudRadar::DrawCircular( float flTime )", 1)
    for a in ("a0", "a1"):
        for fn, c in (("cos", "cx"), ("sin", "cy")):
            tail = tail.replace("%s + %s( %s ) * R" % (c, fn, a), "%s + %s( %s ) * R * CSD_RadarEdge( %s )" % (c, fn, a, a))
    tail = tail.replace("float c0 = cos( a0 ), s0 = sin( a0 ), c1 = cos( a1 ), s1 = sin( a1 );",
        "float c0 = cos( a0 ) * CSD_RadarEdge( a0 ), s0 = sin( a0 ) * CSD_RadarEdge( a0 ), c1 = cos( a1 ) * CSD_RadarEdge( a1 ), s1 = sin( a1 ) * CSD_RadarEdge( a1 );")
    mark = "\t\tif( g_PlayerExtraInfo[i].has_c4 || g_PlayerExtraInfo[i].vip )\n\t\t\tRadar_Plot("
    if tail.count(mark) == 1:
        tail = tail.replace(mark, "\t\t{\n\t\t\tfloat dx = g_PlayerExtraInfo[i].origin.x - me.x, dy = g_PlayerExtraInfo[i].origin.y - me.y;\n"
            "\t\t\tfloat fwd = dx * fx + dy * fy, right = dx * rx + dy * ry;\n"
            "\t\t\tif(( CSD_RadarSquare() ? fmax( fabs( fwd ), fabs( right )) : sqrt( fwd * fwd + right * right )) <= range * 0.92f )\n"
            "\t\t\t\tCSD_RadarLabel( i, (int)(( cx + right * R / range ) / s ), (int)(( cy - fwd * R / range ) / s ));\n\t\t}\n\n" + mark)
    else:
        print("WARN goldclient-defaults: no labels on the round radar")
    tail = tail.replace("255, 255, 255, 255 );\n}", "255, 255, 255, 255 );\n\tCSD_RadarFlushLabels();\n}", 1)
    open(p, "w").write(head + "void CHudRadar::DrawCircular( float flTime )" + tail)
    print("ok round radar shape and labels (%d edge points)" % tail.count("CSD_RadarEdge"))

edit("hud.cpp", [('\tCVAR_CREATE( "hud_speedometer", "0", FCVAR_ARCHIVE );',
  '\tCVAR_CREATE( "hud_speedometer", "0", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_radar_square", "0", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_radar_shownames", "0", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_radar_showhealth", "0", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_radar_fgcolor", "0 0 0 220", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_radar_shapecolor", "158 158 158", FCVAR_ARCHIVE );')], '"hud_radar_square"')

# ---- kill feed: style, outline, fade ----
edit("death.cpp", [
 ('\tbool bCsdKillerMe, bCsdVictimMe; /* CS-Droid: kill feed - is the local player in this row */\n',
  '\tbool bCsdKillerMe, bCsdVictimMe; /* CS-Droid: kill feed - is the local player in this row */\n\tfloat flCsdSpawn; /* CS-Droid: gc fade */\n'),
 ('\tCVAR_CREATE( "hud_deathnotice_gap", "8", FCVAR_ARCHIVE );\n',
  '\tCVAR_CREATE( "hud_deathnotice_gap", "8", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_deathnotice_style", "3", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_deathnotice_outlinethickness", "3", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "hud_deathnotice_fade", "1", FCVAR_ARCHIVE );\n'),
 ('\t\tif( csd_bg > 1.0f )\n\t\t\tcsd_bg = 1.0f;\n',
  '\t\tif( csd_bg > 1.0f )\n\t\t\tcsd_bg = 1.0f;\n'
  '\t\tif( gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_style" ) < 2.0f )\n\t\t\tcsd_bg = 0.0f; /* classic */\n'
  '\t\telse if( csd_bg <= 0.0f )\n\t\t\tcsd_bg = 0.35f;\n'),
 # fade factor for this row
 ('\t\t\tint id = (rgDeathNoticeList[i].iId == -1) ? m_HUD_d_skull : rgDeathNoticeList[i].iId;\n',
  '\t\t\tfloat csd_f = 1.0f; /* CS-Droid: gc fade - 0.2 s in, 0.5 s out */\n'
  '\t\t\tif( gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_fade" ))\n'
  '\t\t\t{\n'
  '\t\t\t\tconst float in = ( flTime - rgDeathNoticeList[i].flCsdSpawn ) / 0.2f;\n'
  '\t\t\t\tconst float out = ( rgDeathNoticeList[i].flDisplayTime - flTime ) / 0.5f;\n'
  '\t\t\t\tcsd_f = bound( 0.0f, in < out ? in : out, 1.0f );\n'
  '\t\t\t}\n'
  '\t\t\tint id = (rgDeathNoticeList[i].iId == -1) ? m_HUD_d_skull : rgDeathNoticeList[i].iId;\n'),
 ('\t\t\t\tbool mine = ', '\t\t\t\tconst float csd_t = gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_outlinethickness" );\n\t\t\t\tbool mine = '),
 ('\t\t\t\tif( edge < 1 )\n\t\t\t\t\tedge = 1;\n',
  '\t\t\t\tedge = (int)( fabs( bound( -20.0f, csd_t, 20.0f )) * ScreenHeight / 720 );\n'
  '\t\t\t\tif( csd_t != 0.0f && edge < 1 )\n\t\t\t\t\tedge = 1;\n'),
 ('\t\t\t\tgEngfuncs.pfnFillRGBABlend( left, top, wide, tall, fr, fg, fb, fa );\n',
  '\t\t\t\tif( gEngfuncs.pfnGetCvarFloat( "hud_deathnotice_style" ) >= 3.0f )\n'
  '\t\t\t\t\tgEngfuncs.pfnFillRGBABlend( left, top, wide, tall, fr, fg, fb, (int)( fa * csd_f ));\n'),
 ('\t\t\t\tif( mine )\n\t\t\t\t{\n',
  '\t\t\t\tif( mine && edge > 0 )\n\t\t\t\t{\n'
  '\t\t\t\t\tif( csd_t < 0.0f ) /* negative: outside the panel */\n'
  '\t\t\t\t\t{\n\t\t\t\t\t\tleft -= edge; top -= edge; wide += edge * 2; tall += edge * 2;\n\t\t\t\t\t}\n'),
], "CS-Droid: gc fade")

p = C + "death.cpp"; s = open(p).read()
if "CS-Droid: gc fade" in s and "csd_f * 240" not in s:
    s = s.replace("215, 45, 30, 240 );", "215, 45, 30, (int)( csd_f * 240 ));")
    for who in ("Killer", "Victim"):
        a = "DrawUtils::SetConsoleTextColor( rgDeathNoticeList[i].%sColor[0], rgDeathNoticeList[i].%sColor[1], rgDeathNoticeList[i].%sColor[2] );" % (who, who, who)
        s = s.replace(a, "DrawUtils::SetConsoleTextColor( rgDeathNoticeList[i].%sColor[0] * csd_f, rgDeathNoticeList[i].%sColor[1] * csd_f, rgDeathNoticeList[i].%sColor[2] * csd_f );" % (who, who, who))
    a = "\t\t\t// Draw death weapon\n"
    s = s.replace(a, "\t\t\tr = (int)( r * csd_f ); g = (int)( g * csd_f ); b = (int)( b * csd_f );\n\n" + a, 1)
    a = "rgDeathNoticeList[i].flDisplayTime = gHUD.m_flTime + hud_deathnotice_time->value;"
    s = s.replace(a, a + "\n\trgDeathNoticeList[i].flCsdSpawn = gHUD.m_flTime;", 1)
    open(p, "w").write(s)
    print("ok kill feed fade (%d outline sides)" % s.count("csd_f * 240"))
PY
