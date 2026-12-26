# Round radar (cl_radartype 2): dark disc, ring, teammates as dots, far teammates as
# arrows on the rim, you in the centre, view direction always up.
#   cl_radarsize  radius in HUD units (default 70)
#   cl_radarrange world units from the centre to the rim (default 800)
import os

def rw(p, fn):
    s = open(p, newline="").read()
    nl = "\r\n" if "\r\n" in s else "\n"
    s = fn(s.replace("\r\n", "\n"))
    open(p, "w", newline="").write(s.replace("\n", nl))

def rep(s, a, b):
    assert s.count(a) == 1, a
    return s.replace(a, b, 1)

H = "cs16-client/cl_dll/include/hud/radar.h"
C = "cs16-client/cl_dll/hud/radar.cpp"

def header(s):
    if "DrawCircular" in s:
        return s
    return rep(s, "\tint iMaxRadius;\n};",
               "\tint iMaxRadius;\n\n\tcvar_t *cl_radarrange, *cl_radarsize;\n\tvoid DrawCircular( float flTime );\n};")

CODE = r'''
// CS-Droid: round radar (cl_radartype 2)
static void Radar_Tri( float x1, float y1, float x2, float y2, float x3, float y3, int r, int g, int b, int a )
{
	gEngfuncs.pTriAPI->Color4ub( r, g, b, a );
	gEngfuncs.pTriAPI->Begin( TRI_TRIANGLES );
	gEngfuncs.pTriAPI->TexCoord2f( 0.5f, 0.5f );
	gEngfuncs.pTriAPI->Vertex3f( x1, y1, 0 );
	gEngfuncs.pTriAPI->TexCoord2f( 0.5f, 0.5f );
	gEngfuncs.pTriAPI->Vertex3f( x2, y2, 0 );
	gEngfuncs.pTriAPI->TexCoord2f( 0.5f, 0.5f );
	gEngfuncs.pTriAPI->Vertex3f( x3, y3, 0 );
	gEngfuncs.pTriAPI->End();
}

static void Radar_Plot( float cx, float cy, float R, float range, const Vector &me, float fx, float fy, float rx, float ry,
	const Vector &org, int r, int g, int b, float s )
{
	float dx = org.x - me.x, dy = org.y - me.y;
	float fwd = dx * fx + dy * fy;
	float right = dx * rx + dy * ry;
	float dist = sqrt( fwd * fwd + right * right );

	if( dist < 1.0f )
		return;

	if( dist <= range * 0.92f )
	{
		float k = R / range;
		float px = cx + right * k;
		float py = cy - fwd * k;
		float h = 2.5f * s;

		Radar_Tri( px - h, py - h, px + h, py - h, px + h, py + h, r, g, b, 255 );
		Radar_Tri( px - h, py - h, px + h, py + h, px - h, py + h, r, g, b, 255 );
	}
	else
	{
		// too far: arrow on the rim pointing outwards
		float nx = right / dist, ny = -fwd / dist;
		float tipx = cx + nx * R * 0.99f, tipy = cy + ny * R * 0.99f;
		float bx = tipx - nx * 7.0f * s, by = tipy - ny * 7.0f * s;
		float px = -ny * 3.5f * s, py = nx * 3.5f * s;

		Radar_Tri( tipx, tipy, bx + px, by + py, bx - px, by - py, r, g, b, 255 );
	}
}

void CHudRadar::DrawCircular( float flTime )
{
	const float s = gHUD.m_flScale;
	const float R = ( cl_radarsize->value > 20.0f ? cl_radarsize->value : 70.0f ) * s;
	const float range = cl_radarrange->value > 100.0f ? cl_radarrange->value : 800.0f;
	const float cx = 8.0f * s + R, cy = 8.0f * s + R;
	const int iTeamNumber = g_PlayerExtraInfo[ gHUD.m_Scoreboard.m_iPlayerNum ].teamnumber;
	const float yaw = DEG2RAD( gHUD.m_vecAngles.y );
	const float fx = cos( yaw ), fy = sin( yaw );
	const float rx = sin( yaw ), ry = -cos( yaw );
	const Vector me = gHUD.m_vecOrigin;
	const int N = 48;

	gEngfuncs.pTriAPI->RenderMode( kRenderTransTexture );
	gEngfuncs.pTriAPI->CullFace( TRI_NONE );
	gRenderAPI.GL_Bind( 0, gHUD.m_WhiteTex );

	// background disc and ring
	for( int i = 0; i < N; i++ )
	{
		float a0 = 2.0f * M_PI * i / N, a1 = 2.0f * M_PI * ( i + 1 ) / N;
		float c0 = cos( a0 ), s0 = sin( a0 ), c1 = cos( a1 ), s1 = sin( a1 );
		float ro = R + 2.0f * s;

		Radar_Tri( cx, cy, cx + c0 * R, cy + s0 * R, cx + c1 * R, cy + s1 * R, 0, 0, 0, 150 );
		Radar_Tri( cx + c0 * R, cy + s0 * R, cx + c0 * ro, cy + s0 * ro, cx + c1 * ro, cy + s1 * ro, 200, 200, 200, 220 );
		Radar_Tri( cx + c0 * R, cy + s0 * R, cx + c1 * ro, cy + s1 * ro, cx + c1 * R, cy + s1 * R, 200, 200, 200, 220 );
	}

	int tr = 255, tg = 80, tb = 80;	// terrorists: red
	if( iTeamNumber == TEAM_CT )
	{
		tr = 80; tg = 200; tb = 255;	// counter-terrorists: cyan
	}

	for( int i = 0; i < 33; i++ )
	{
		if( i == gHUD.m_Scoreboard.m_iPlayerNum || g_PlayerExtraInfo[i].dead )
			continue;

		if( g_PlayerExtraInfo[i].teamnumber != iTeamNumber )
			continue;

		if( !FlashTime( flTime, &g_PlayerExtraInfo[i] ))
			continue;

		if( g_PlayerExtraInfo[i].has_c4 || g_PlayerExtraInfo[i].vip )
			Radar_Plot( cx, cy, R, range, me, fx, fy, rx, ry, g_PlayerExtraInfo[i].origin, 255, 220, 40, s );
		else
			Radar_Plot( cx, cy, R, range, me, fx, fy, rx, ry, g_PlayerExtraInfo[i].origin, tr, tg, tb, s );
	}

	if( iTeamNumber == TEAM_TERRORIST )
	{
		if( !g_PlayerExtraInfo[33].dead && g_PlayerExtraInfo[33].radarflashes && FlashTime( flTime, &g_PlayerExtraInfo[33] ))
			Radar_Plot( cx, cy, R, range, me, fx, fy, rx, ry, g_PlayerExtraInfo[33].origin, 255, 40, 40, s );
	}
	else if( iTeamNumber == TEAM_CT )
	{
		for( int i = 1; i <= MAX_HOSTAGES; i++ )
		{
			if( !HostageFlashTime( flTime, g_HostageInfo + i ))
				continue;

			if( g_HostageInfo[i].dead )
				Radar_Plot( cx, cy, R, range, me, fx, fy, rx, ry, g_HostageInfo[i].origin, 255, 40, 40, s );
			else
				Radar_Plot( cx, cy, R, range, me, fx, fy, rx, ry, g_HostageInfo[i].origin, 60, 100, 255, s );
		}
	}

	// you, in the centre, looking up
	Radar_Tri( cx, cy - 5.0f * s, cx - 4.0f * s, cy + 4.0f * s, cx + 4.0f * s, cy + 4.0f * s, 255, 255, 255, 255 );
}
'''

def cpp(s):
    if "Radar_Plot" in s:
        return s
    s = rep(s, '\tcl_radartype = CVAR_CREATE( "cl_radartype", "0", FCVAR_ARCHIVE );\n',
            '\tcl_radartype = CVAR_CREATE( "cl_radartype", "0", FCVAR_ARCHIVE );\n'
            '\tcl_radarrange = CVAR_CREATE( "cl_radarrange", "800", FCVAR_ARCHIVE );\n'
            '\tcl_radarsize = CVAR_CREATE( "cl_radarsize", "70", FCVAR_ARCHIVE );\n')
    s = rep(s, '\tif( cl_radartype->value )\n\t{\n\t\tSPR_Set(m_hRadarOpaque.spr, 200, 200, 200);',
            '\tif( cl_radartype->value >= 2.0f && bUseRenderAPI )\n\t{\n\t\tDrawCircular( flTime );\n\t\treturn 0;\n\t}\n\n'
            '\tif( cl_radartype->value )\n\t{\n\t\tSPR_Set(m_hRadarOpaque.spr, 200, 200, 200);')
    return s.rstrip("\n") + "\n" + CODE

rw(H, header)
rw(C, cpp)
print("round radar ok")
