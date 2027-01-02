#!/bin/bash
# CS2-style teammate ID and team equipment. Also makes hud_headname,
# csd_vibrance and csd_shadows stay saved: they are now registered before
# config.cfg runs. Runs after zzzz-desktop.sh.
set -e
python3 - <<'PY'
import re
def read(p): return open(p, encoding='utf-8', errors='surrogateescape').read()
def write(p, s): open(p, 'w', encoding='utf-8', errors='surrogateescape').write(s)

H = 'cs16-client/cl_dll/hud_redraw.cpp'
NEW = r'''// CS2-style teammate ID: a marker and name always, equipment in freeze time
// or while +cl_show_team_equipment is held
float g_csdMaxSpeed;
static bool csdShowEquip;
static void CSD_EquipDown( void ) { csdShowEquip = true; }
static void CSD_EquipUp( void ) { csdShowEquip = false; }

void CSD_TeamViewInit( void )
{
	gEngfuncs.pfnRegisterVariable( "hud_headname", "1", FCVAR_ARCHIVE );
	gEngfuncs.pfnRegisterVariable( "cl_teamid_equipment_always", "0", FCVAR_ARCHIVE );
	gEngfuncs.pfnRegisterVariable( "csd_vibrance", "1", FCVAR_ARCHIVE );
	gEngfuncs.pfnRegisterVariable( "csd_shadows", "0.4", FCVAR_ARCHIVE );
	gEngfuncs.pfnAddCommand( "+cl_show_team_equipment", CSD_EquipDown );
	gEngfuncs.pfnAddCommand( "-cl_show_team_equipment", CSD_EquipUp );
}

// kill feed icon for a p_ weapon model
static int CSD_WeaponIcon( const char *model )
{
	const char *p = model ? strstr( model, "p_" ) : NULL;
	if( !p )
		return -1;

	char name[64], icon[72];
	strlcpy( name, p + 2, sizeof( name ));
	char *dot = strrchr( name, '.' );
	if( dot )
		*dot = 0;
	if( !strncmp( name, "shield_", 7 ))
		memmove( name, name + 7, strlen( name + 7 ) + 1 );

	const char *n = name;
	if( !strcmp( n, "mp5" )) n = "mp5navy";
	else if( !strcmp( n, "hegrenade" )) n = "grenade";

	snprintf( icon, sizeof( icon ), "d_%s", n );
	return gHUD.GetSpriteIndex( icon );
}

static void CSD_HeadNames( void )
{
	cl_entity_t *local = gEngfuncs.GetLocalPlayer();
	if( !gEngfuncs.pfnGetCvarFloat( "hud_headname" ) || !local )
		return;
	const int me = local->index;
	if( me < 1 || me > MAX_PLAYERS )
		return;
	const bool spec = g_iUser1 != 0;
	// the game holds max speed at 1 during freeze time
	const bool equip = spec || csdShowEquip || ( g_csdMaxSpeed > 0.0f && g_csdMaxSpeed <= 1.0f )
		|| gEngfuncs.pfnGetCvarFloat( "cl_teamid_equipment_always" );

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
		org.z += 42;
		if( gEngfuncs.pTriAPI->WorldToScreen( org, screen ))
			continue; // behind the camera

		const int cx = (int)(( 1.0f + screen[0] ) * ScreenWidth * 0.5f );
		int y = (int)(( 1.0f - screen[1] ) * ScreenHeight * 0.5f );

		int r = 110, g = 170, b = 255; // CT
		if( g_PlayerExtraInfo[i].teamnumber == 1 )
		{
			r = 245; g = 195; b = 70; // T
		}

		// small downward triangle
		const int size = max( 5, ScreenHeight / 80 );
		for( int row = 0; row < size; row++ )
			FillRGBABlend( cx - ( size - row ), y - size + row, ( size - row ) * 2 + 1, 1, r, g, b, 255 );
		y -= size + 3;

		int w, h;
		gEngfuncs.pfnDrawConsoleStringLen( info.name, &w, &h );
		y -= h;
		gEngfuncs.pfnDrawSetTextColor( 0.0f, 0.0f, 0.0f );
		gEngfuncs.pfnDrawConsoleString( cx - w / 2 + 1, y + 1, info.name );
		gEngfuncs.pfnDrawSetTextColor( r / 255.0f, g / 255.0f, b / 255.0f );
		gEngfuncs.pfnDrawConsoleString( cx - w / 2, y, info.name );

		if( !equip )
			continue;

		// held weapon, then bomb or defuse kit
		int icons[2], count = 0, total = 0, tall = 0;
		model_t *m = e->curstate.weaponmodel ? gEngfuncs.hudGetModelByIndex( e->curstate.weaponmodel ) : NULL;
		int weapon = m ? CSD_WeaponIcon( m->name ) : -1;
		if( weapon >= 0 )
			icons[count++] = weapon;
		int extra = g_PlayerExtraInfo[i].has_c4 ? gHUD.GetSpriteIndex( "d_c4" )
			: g_PlayerExtraInfo[i].has_defuse_kit ? gHUD.GetSpriteIndex( "defuser" ) : -1;
		if( extra >= 0 )
			icons[count++] = extra;

		for( int k = 0; k < count; k++ )
		{
			const wrect_t &rc = gHUD.GetSpriteRect( icons[k] );
			total += rc.right - rc.left + 4;
			tall = max( tall, (int)( rc.bottom - rc.top ));
		}
		int x = cx - total / 2;
		y -= tall + 2;
		for( int k = 0; k < count; k++ )
		{
			const wrect_t &rc = gHUD.GetSpriteRect( icons[k] );
			SPR_Set( gHUD.GetSprite( icons[k] ), 235, 235, 235 );
			SPR_DrawAdditive( 0, x, y, &gHUD.GetSpriteRect( icons[k] ));
			x += rc.right - rc.left + 4;
		}
	}
}

'''
s = read(H)
a = s.index('// Names above players:')
b = s.index('int CHud :: Redraw', a)
write(H, s[:a] + NEW + s[b:])

P = 'cs16-client/cl_dll/hud.cpp'
s = read(P)
head = 'void CHud :: Init( void )\n{\n'
assert head in s
write(P, s.replace(head, head + '\textern void CSD_TeamViewInit( void );\n\tCSD_TeamViewInit();\n\n', 1))

E = 'cs16-client/cl_dll/entity.cpp'
s = read(E)
m = re.search(r'HUD_TxferLocalOverrides\s*\([^)]*\)\s*\{\r?\n', s)
assert m, 'HUD_TxferLocalOverrides not found'
write(E, s[:m.end()] + '\textern float g_csdMaxSpeed;\n\tg_csdMaxSpeed = client->maxspeed;\n\n' + s[m.end():])
PY
