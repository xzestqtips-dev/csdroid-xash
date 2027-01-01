#!/bin/bash
# Desktop parity: head names, crosshair recovery, radar rotation, smoke colour/density, menu switches.
# Run after the other scripts, from the directory holding cs16-client/.
set -e
python3 - <<'PY'
def sub(path, old, new):
    s = open(path, encoding='utf-8', errors='surrogateescape').read()
    assert s.count(old) >= 1, "anchor missing in %s: %s" % (path, old)
    open(path, 'w', encoding='utf-8', errors='surrogateescape').write(s.replace(old, new, 1))

A = 'cs16-client/cl_dll/ammo.cpp'
sub(A, 'CVAR_CREATE( "cl_crosshair_alpha", "1", FCVAR_ARCHIVE );',
       'CVAR_CREATE( "cl_crosshair_alpha", "1", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "cl_crosshair_recoverytime_on_fps", "1", FCVAR_ARCHIVE );')
sub(A, 'm_flCrosshairDistance -= ( m_flCrosshairDistance * 0.013 + 0.1 );',
       '''// 1: recover a step per frame (classic). 0: same speed at any FPS, as at 100 FPS
		float step = 1.0f;
		if( !gEngfuncs.pfnGetCvarFloat( "cl_crosshair_recoverytime_on_fps" ))
			step = min( max( (float)gHUD.m_flTimeDelta * 100.0f, 0.0f ), 10.0f );
		m_flCrosshairDistance -= ( m_flCrosshairDistance * 0.013 + 0.1 ) * step;''')

H = 'cs16-client/cl_dll/hud_redraw.cpp'
sub(H, 'int CHud :: Redraw( float flTime, int intermission )', '''// Names above players: teammates while alive, everyone while spectating
static void CSD_HeadNames( void )
{
	static cvar_t *cv = gEngfuncs.pfnRegisterVariable( "hud_headname", "1", FCVAR_ARCHIVE );
	cl_entity_t *local = gEngfuncs.GetLocalPlayer();
	if( !cv->value || !local )
		return;
	const int me = local->index;
	if( me < 1 || me > MAX_PLAYERS )
		return;
	const bool spec = g_iUser1 != 0;

	for( int i = 1; i <= MAX_PLAYERS; i++ )
	{
		cl_entity_t *e = gEngfuncs.GetEntityByIndex( i );
		if( i == me || !e || !e->player || e->curstate.messagenum < local->curstate.messagenum )
			continue;
		if( g_PlayerExtraInfo[i].dead || ( e->curstate.effects & EF_NODRAW ))
			continue;
		if( spec ? i == g_iUser2 : g_PlayerExtraInfo[i].teamnumber != g_PlayerExtraInfo[me].teamnumber )
			continue;

		hud_player_info_t info;
		gEngfuncs.pfnGetPlayerInfo( i, &info );
		if( !info.name || !info.name[0] )
			continue;

		vec3_t org = e->origin, screen;
		org.z += 45;
		if( gEngfuncs.pTriAPI->WorldToScreen( org, screen ))
			continue; // behind the camera

		int w, h;
		gEngfuncs.pfnDrawConsoleStringLen( info.name, &w, &h );
		const int x = (int)(( 1.0f + screen[0] ) * ScreenWidth * 0.5f ) - w / 2;
		const int y = (int)(( 1.0f - screen[1] ) * ScreenHeight * 0.5f ) - h;
		if( g_PlayerExtraInfo[i].teamnumber == 1 )
			gEngfuncs.pfnDrawSetTextColor( 1.0f, 0.25f, 0.25f );
		else
			gEngfuncs.pfnDrawSetTextColor( 0.6f, 0.8f, 1.0f );
		gEngfuncs.pfnDrawConsoleString( x, y, info.name );
	}
}

int CHud :: Redraw( float flTime, int intermission )''')
s = open(H, encoding='utf-8', errors='surrogateescape').read()
head, body = s.split('int CHud :: Redraw( float flTime, int intermission )', 1)
end = body.index('\n}\n')
fn = body[:end]
k = fn.rindex('return ')
fn = fn[:k] + 'if( !intermission && m_pCvarDraw->value )\n\t\tCSD_HeadNames();\n\n\t' + fn[k:]
open(H, 'w', encoding='utf-8', errors='surrogateescape').write(head + 'int CHud :: Redraw( float flTime, int intermission )' + fn + body[end:])

# --- radar rotation, smoke colour / density, menu switches ---
R = 'cs16-client/cl_dll/hud/radar.cpp'
sub(R, 'cl_radartype = CVAR_CREATE( "cl_radartype", "0", FCVAR_ARCHIVE );',
       'cl_radartype = CVAR_CREATE( "cl_radartype", "0", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "hud_radar_rotate", "1", FCVAR_ARCHIVE );')
sub(R, 'DEG2RAD( vAngles.y - RAD2DEG',
       'DEG2RAD(( gEngfuncs.pfnGetCvarFloat( "hud_radar_rotate" ) ? vAngles.y : 90.0f ) - RAD2DEG')

S = 'cs16-client/cl_dll/volumetric_smoke.cpp'
sub(S, 'cv_smoke = gEngfuncs.pfnRegisterVariable(',
       'gEngfuncs.pfnRegisterVariable( "cl_smokegren_color", "150 150 150", FCVAR_ARCHIVE );\n\tgEngfuncs.pfnRegisterVariable( "cl_smokegren_full_density", "0", FCVAR_ARCHIVE );\n\tcv_smoke = gEngfuncs.pfnRegisterVariable(')
sub(S, 'gEngfuncs.pTriAPI->Color4f( shade, shade, shade, 0.95f * list[i].alpha );',
       '''// 150 150 150 keeps the original grey
		int c[3] = { 150, 150, 150 };
		sscanf( gEngfuncs.pfnGetCvarString( "cl_smokegren_color" ), "%d %d %d", &c[0], &c[1], &c[2] );
		float a = 0.95f * list[i].alpha;
		if( gEngfuncs.pfnGetCvarFloat( "cl_smokegren_full_density" ) && list[i].dist >= 56.0f )
			a = 1.0f;
		gEngfuncs.pTriAPI->Color4f( min( max( shade * c[0] / 150.0f, 0.0f ), 1.0f ),
			min( max( shade * c[1] / 150.0f, 0.0f ), 1.0f ), min( max( shade * c[2] / 150.0f, 0.0f ), 1.0f ), a );''')

M = 'cs16-client/3rdparty/mainui_cpp/menus/AdvancedControls.cpp'
sub(M, 'sway, bob, health, money;', 'sway, bob, health, money, headnames, rotate, recover;')
sub(M, 'money.LinkCvar( "scoreboard_showmoney" );', '''money.LinkCvar( "scoreboard_showmoney" );
	headnames.LinkCvar( "hud_headname" );
	rotate.LinkCvar( "hud_radar_rotate" );
	recover.LinkCvar( "cl_crosshair_recoverytime_on_fps" );''')
sub(M, 'money.WriteCvar();', 'money.WriteCvar();\n\theadnames.WriteCvar();\n\trotate.WriteCvar();\n\trecover.WriteCvar();')
sub(M, 'AddItem( money );', '''AddItem( money );

	headnames.SetNameAndStatus( L( "Head names" ), L( "Show names above players" ));
	headnames.SetCoord( 480, 460 );
	rotate.SetNameAndStatus( L( "Rotate radar" ), L( "Radar turns with your view" ));
	rotate.SetCoord( 480, 510 );
	recover.SetNameAndStatus( L( "FPS-based recovery" ), L( "Crosshair recovery depends on FPS" ));
	recover.SetCoord( 480, 560 );
	AddItem( headnames );
	AddItem( rotate );
	AddItem( recover );''')
sub(R, 'const float yaw = DEG2RAD( gHUD.m_vecAngles.y );',
       'const float yaw = DEG2RAD( gEngfuncs.pfnGetCvarFloat( "hud_radar_rotate" ) ? gHUD.m_vecAngles.y : 90.0f );')
PY
