#!/bin/bash
# Customizable radar (separate patch). Run from the directory holding cs16-client/, after patch.sh
# and goldclient-features.sh. New console settings (all saved):
#   hud_radar_x, hud_radar_y   move the radar (default 0 0, units are HUD pixels)
#   hud_radar_color "r g b" or "#RRGGBB"  background tint for cl_radartype 0 and 1, default "25 75 25"
#   hud_radar_alpha 0..1       background brightness, default 1
#   hud_radar_teamcolor "r g b" teammate dot colour, default "255 255 255"
#   hud_radar_dotsize 0.5..4   dot size multiplier, default 1
#   hud_radar_location 0/1     show the location name under the radar, default 1
python3 - <<'PY'
import re
def load(p): return open(p).read()
base = "cs16-client/cl_dll/"

p = base + "hud.cpp"
s = load(p)
if "hud_radar_teamcolor" not in s:
    a = '\tCVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );'
    if s.count(a) != 1:
        print("WARN custom-radar: hud.cpp anchor not found"); raise SystemExit(0)
    s = s.replace(a, a + '\n\t// CS-Droid: customizable radar\n'
        '\tCVAR_CREATE( "hud_radar_x", "0", FCVAR_ARCHIVE );\n'
        '\tCVAR_CREATE( "hud_radar_y", "0", FCVAR_ARCHIVE );\n'
        '\tCVAR_CREATE( "hud_radar_color", "25 75 25", FCVAR_ARCHIVE );\n'
        '\tCVAR_CREATE( "hud_radar_alpha", "1", FCVAR_ARCHIVE );\n'
        '\tCVAR_CREATE( "hud_radar_teamcolor", "255 255 255", FCVAR_ARCHIVE );\n'
        '\tCVAR_CREATE( "hud_radar_dotsize", "1", FCVAR_ARCHIVE );\n'
        '\tCVAR_CREATE( "hud_radar_location", "1", FCVAR_ARCHIVE );', 1)
    open(p, "w").write(s)

p = base + "hud/radar.cpp"
s = load(p)
if "g_csd_rx" in s:
    raise SystemExit(0)
def need(a, n=1):
    if s.count(a) != n:
        print("WARN custom-radar: skipped (anchor not found: %s)" % a[:50]); raise SystemExit(0)
decl = "static float g_csd_radar_scale = 32.0f;\n"
need(decl)
helpers = decl + '''
// CS-Droid: customizable radar settings, refreshed every frame in Draw
static int   g_csd_rx = 0, g_csd_ry = 0;
static float g_csd_dotscale = 1.0f;

static void CSD_RadarColor( const char *cvar, int dr, int dg, int db, int *r, int *g, int *b )
{
	cvar_t *c = gEngfuncs.pfnGetCvarPointer( cvar );
	int rr = dr, gg = dg, bb = db;
	if( c && c->string && c->string[0] == '#' )
	{
		// #RRGGBB or #RGB
		unsigned int hr, hg, hb;
		size_t len = strlen( c->string + 1 );
		if( len == 6 && sscanf( c->string + 1, "%2x%2x%2x", &hr, &hg, &hb ) == 3 )
			rr = hr, gg = hg, bb = hb;
		else if( len == 3 && sscanf( c->string + 1, "%1x%1x%1x", &hr, &hg, &hb ) == 3 )
			rr = hr * 17, gg = hg * 17, bb = hb * 17;
	}
	else if( c && c->string && sscanf( c->string, "%d %d %d", &rr, &gg, &bb ) != 3 )
		rr = dr, gg = dg, bb = db;
	*r = bound( 0, rr, 255 ); *g = bound( 0, gg, 255 ); *b = bound( 0, bb, 255 );
}
'''
s = s.replace(decl, helpers, 1)

old = ('\tif( cl_radartype->value )\n\t{\n\t\tSPR_Set(m_hRadarOpaque.spr, 200, 200, 200);\n\t\tSPR_DrawHoles(0, 0, 0, &m_hRadarOpaque.rect);\n\t}\n'
       '\telse\n\t{\n\t\tSPR_Set( m_hRadar.spr, 25, 75, 25 );\n\t\tSPR_DrawAdditive( 0, 0, 0, &m_hRadarOpaque.rect );\n\t}\n')
need(old)
new = '''\t{ // CS-Droid: customizable radar - position, tint, brightness, dot size
\t\tstatic cvar_t *cx = gEngfuncs.pfnGetCvarPointer( "hud_radar_x" );
\t\tstatic cvar_t *cy = gEngfuncs.pfnGetCvarPointer( "hud_radar_y" );
\t\tstatic cvar_t *ca = gEngfuncs.pfnGetCvarPointer( "hud_radar_alpha" );
\t\tstatic cvar_t *cd = gEngfuncs.pfnGetCvarPointer( "hud_radar_dotsize" );
\t\tg_csd_rx = cx ? (int)cx->value : 0;
\t\tg_csd_ry = cy ? (int)cy->value : 0;
\t\tg_csd_dotscale = cd ? bound( 0.5f, cd->value, 4.0f ) : 1.0f;
\t\tfloat alpha = ca ? bound( 0.0f, ca->value, 1.0f ) : 1.0f;
\t\tint tr, tg, tb;
\t\tif( cl_radartype->value )
\t\t{
\t\t\tCSD_RadarColor( "hud_radar_color", 200, 200, 200, &tr, &tg, &tb );
\t\t\tSPR_Set( m_hRadarOpaque.spr, (int)( tr * alpha ), (int)( tg * alpha ), (int)( tb * alpha ));
\t\t\tSPR_DrawHoles( 0, g_csd_rx, g_csd_ry, &m_hRadarOpaque.rect );
\t\t}
\t\telse
\t\t{
\t\t\tCSD_RadarColor( "hud_radar_color", 25, 75, 25, &tr, &tg, &tb );
\t\t\tSPR_Set( m_hRadar.spr, (int)( tr * alpha ), (int)( tg * alpha ), (int)( tb * alpha ));
\t\t\tSPR_DrawAdditive( 0, g_csd_rx, g_csd_ry, &m_hRadarOpaque.rect );
\t\t}
\t}
'''
s = s.replace(old, new, 1)

need('\t\t\tDrawUtils::UnpackRGB( r, g, b, RGB_WHITE );\n')
s = s.replace('\t\t\tDrawUtils::UnpackRGB( r, g, b, RGB_WHITE );\n',
              '\t\t\tCSD_RadarColor( "hud_radar_teamcolor", 255, 255, 255, &r, &g, &b );\n', 1)

need('\tDrawPlayerLocation( ( m_hRadarOpaque.rect.Height() ) + 10 );\n')
s = s.replace('\tDrawPlayerLocation( ( m_hRadarOpaque.rect.Height() ) + 10 );\n',
              '\t{\n\t\tstatic cvar_t *cl = gEngfuncs.pfnGetCvarPointer( "hud_radar_location" );\n'
              '\t\tif( !cl || cl->value )\n\t\t\tDrawPlayerLocation( ( m_hRadarOpaque.rect.Height() ) + 10 + g_csd_ry );\n\t}\n', 1)
need('\t\tif( x < 0 ) x = 0;\n')
s = s.replace('\t\tif( x < 0 ) x = 0;\n', '\t\tif( x < 0 ) x = 0;\n\t\tx += g_csd_rx;\n', 1)

# every dot is drawn relative to iMaxRadius: shift all of them with the radar
s = s.replace("iMaxRadius + x", "iMaxRadius + g_csd_rx + x").replace("iMaxRadius + y", "iMaxRadius + g_csd_ry + y")
# dot sizes follow hud_radar_dotsize
s, n = re.subn(r"const int size = (\d);", r"const int size = max( 1, (int)( \1 * g_csd_dotscale + 0.5f ));", s)
assert n == 4, n
open(p, "w").write(s)
print("ok custom radar")
PY

python3 overlay/hud_glow.py
