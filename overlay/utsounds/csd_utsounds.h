// CS-Droid: client-side port of the UTSounds 2.1 AMX Mod X plugin by Lev
// (rules and texts follow its utsounds.ini; "crowbar" kills map to the knife)
#pragma once

static int   csd_ut_multi[MAX_PLAYERS + 1], csd_ut_spree[MAX_PLAYERS + 1];
static float csd_ut_until[MAX_PLAYERS + 1];
static bool  csd_ut_first = true, csd_ut_joined = false;
static bool  csd_ut_mine = false; // the death being handled was caused by the local player

struct csd_ut_line { char text[96]; float until; int r, g, b, row; };
static csd_ut_line csd_ut_hud[8];

static const struct { int kills; float wait; const char *hud, *chat, *snd; } csd_ut_mk[] = {
	{ 2, 4.5f, "Double Kill!", "double killing", "doublekill" },
	{ 3, 4.0f, "Triple Kill!", "triple killing", "triplekill" },
	{ 4, 3.5f, "Multi Kill!", "multi killing", "multikill" },
	{ 5, 3.0f, "Mega Kill!!", "mega killing", "megakill" },
	{ 6, 2.5f, "ULTRA KILL!!", "ultra killing", "ultrakill" },
	{ 7, 2.0f, "M O N S T E R   K I L L !!!", "MONSTER killing", "monsterkill" },
};

static const struct { int kills; const char *hud, *chat, *snd; } csd_ut_ks[] = {
	{ 5, "Killing Spree!", "is on a killing spree!", "killingspree" },
	{ 10, "Rampage!", "is on a rampage!", "rampage" },
	{ 20, "Dominating!", "is dominating!", "dominating" },
	{ 30, "Unstoppable!", "is unstoppable!", "unstoppable" },
	{ 50, "GODLIKE!", "is Godlike!", "godlike" },
	{ 90, "WICKED SICK!", "is wicked sick!", "wickedsick" },
};

static bool CSD_UT_On( void ) { return CVAR_GET_FLOAT( "cl_utsounds" ) > 0.0f; }

static void CSD_UT_Reset( void )
{
	memset( csd_ut_multi, 0, sizeof( csd_ut_multi ));
	memset( csd_ut_spree, 0, sizeof( csd_ut_spree ));
	memset( csd_ut_until, 0, sizeof( csd_ut_until ));
	memset( csd_ut_hud, 0, sizeof( csd_ut_hud ));
	csd_ut_first = true;
	csd_ut_joined = false;
}

// same loudness as the plugin's "spk": full volume, scaled by the game volume setting
static void CSD_UT_Play( const char *name )
{
	char path[64];
	snprintf( path, sizeof( path ), "utsounds/%s.wav", name );
	PlaySound( path, 1.0f );
}

// only for deaths the local player caused: HUD text or chat line, plus the sound
static void CSD_UT_Announce( int who, int row, const char *hud, const char *chat, const char *snd, int r, int g, int b )
{
	if( !CSD_UT_On( ) || !csd_ut_mine )
		return;

	if( g_PlayerInfoList[who].thisplayer )
	{
		csd_ut_line &l = csd_ut_hud[row];
		strlcpy( l.text, hud, sizeof( l.text ));
		l.until = gHUD.m_flTime + 3.0f;
		l.r = r; l.g = g; l.b = b; l.row = row;
	}
	else gHUD.m_SayText.SayTextPrint( chat, strlen( chat ) + 1 );

	if( snd )
		CSD_UT_Play( snd );
}

static void CSD_UT_Death( int killer, int victim, int headshot, const char *weapon )
{
	if( victim < 1 || victim > MAX_PLAYERS )
		return;
	if( killer < 1 || killer > MAX_PLAYERS )
		killer = victim;

	// other players' kills are still counted (first blood, sprees), just not announced
	csd_ut_mine = g_PlayerInfoList[killer].thisplayer != 0;

	const bool self = killer == victim;
	const char *k = g_PlayerInfoList[killer].name ? g_PlayerInfoList[killer].name : "";
	const char *v = g_PlayerInfoList[victim].name ? g_PlayerInfoList[victim].name : "";
	const char *vn = self ? "himself" : v;
	char msg[192];

	if( csd_ut_first )
	{
		csd_ut_first = false;
		snprintf( msg, sizeof( msg ), "%s drew first blood\n", k );
		CSD_UT_Announce( killer, 0, "First Blood!", msg, "firstblood", 255, 0, 0 );
	}

	if( headshot )
	{
		snprintf( msg, sizeof( msg ), "%s headshot killed %s with %s\n", k, vn, weapon );
		CSD_UT_Announce( killer, 1, "Headshot!", msg, "headshot", 255, 0, 0 );
	}

	if( !strcmp( weapon, "knife" ))
	{
		static const char *ky[] = { "ky1", "ky2", "ky3" };
		snprintf( msg, sizeof( msg ), "%s killed %s with knife\n", k, vn );
		CSD_UT_Announce( killer, 2, "Humiliation!", msg, ky[rand() % 3], 255, 100, 55 );
	}

	if( self )
	{
		csd_ut_multi[victim] = 0;
		if( csd_ut_spree[victim] >= csd_ut_ks[0].kills )
		{
			snprintf( msg, sizeof( msg ), "%s killed himself\n", v );
			CSD_UT_Announce( victim, 3, "Holyshit!", msg, "holyshit", 255, 0, 0 );
			snprintf( msg, sizeof( msg ), "%s's killing spree was ended by himself\n", v );
			CSD_UT_Announce( victim, 4, "Killing spree ended!", msg, NULL, 0, 0, 255 );
		}
		csd_ut_spree[victim] = 0;
		return;
	}

	const int team = g_PlayerExtraInfo[killer].teamnumber;
	if( team && team == g_PlayerExtraInfo[victim].teamnumber )
	{
		snprintf( msg, sizeof( msg ), "%s killed his teammate %s\n", k, v );
		CSD_UT_Announce( killer, 3, "Holyshit!", msg, "holyshit", 255, 0, 0 );
		if( csd_ut_spree[killer] >= csd_ut_ks[0].kills )
		{
			snprintf( msg, sizeof( msg ), "%s's killing spree was ended by himself\n", k );
			CSD_UT_Announce( killer, 4, "Killing spree ended!", msg, NULL, 0, 0, 255 );
		}
		csd_ut_multi[killer] = csd_ut_spree[killer] = 0;
		return;
	}

	// multikill
	if( gHUD.m_flTime > csd_ut_until[killer] )
		csd_ut_multi[killer] = 0;
	const int m = ++csd_ut_multi[killer];
	const int last = V_ARRAYSIZE( csd_ut_mk ) - 1;
	if( m >= 2 )
	{
		const int i = m - 2 > last ? last : m - 2;
		snprintf( msg, sizeof( msg ), "%s %s\n", k, csd_ut_mk[i].chat );
		CSD_UT_Announce( killer, 5, csd_ut_mk[i].hud, msg, csd_ut_mk[i].snd, 255, 0, 0 );
	}
	// time allowed for the next kill is that of the level it would reach
	csd_ut_until[killer] = gHUD.m_flTime + csd_ut_mk[m - 1 > last ? last : m - 1].wait;
	csd_ut_multi[victim] = 0;

	// killing spree
	const int n = ++csd_ut_spree[killer];
	const int top = V_ARRAYSIZE( csd_ut_ks ) - 1;
	int level = -1;
	for( int i = 0; i <= top; i++ )
		if( csd_ut_ks[i].kills == n )
			level = i;
	if( level < 0 && n % csd_ut_ks[top].kills == 0 )
		level = top;
	if( level >= 0 )
	{
		snprintf( msg, sizeof( msg ), "%s %s\n", k, csd_ut_ks[level].chat );
		CSD_UT_Announce( killer, 6, csd_ut_ks[level].hud, msg, csd_ut_ks[level].snd, 0, 0, 255 );
	}

	if( csd_ut_spree[victim] >= csd_ut_ks[0].kills )
	{
		snprintf( msg, sizeof( msg ), "%s's killing spree was ended by %s\n", v, k );
		CSD_UT_Announce( victim, 4, "Killing spree ended!", msg, level < 0 ? "strangecrap" : NULL, 0, 0, 255 );
	}
	csd_ut_spree[victim] = 0;
}

static bool CSD_UT_Showing( float flTime )
{
	for( int i = 0; i < 8; i++ )
		if( csd_ut_hud[i].until > flTime )
			return true;
	return false;
}

static void CSD_UT_Draw( float flTime )
{
	for( int i = 0; i < 8; i++ )
	{
		csd_ut_line &l = csd_ut_hud[i];
		if( l.until <= flTime )
			continue;
		int x = ( ScreenWidth - DrawUtils::ConsoleStringLen( l.text )) / 2;
		DrawUtils::SetConsoleTextColor( l.r / 255.0f, l.g / 255.0f, l.b / 255.0f );
		DrawUtils::DrawConsoleString( x, ScreenHeight / 4 + 20 * l.row, l.text );
	}
}

// first spawn on this map
void CSD_UT_Spawn( void )
{
	if( csd_ut_joined || !CSD_UT_On( ))
		return;
	for( int i = 1; i <= MAX_PLAYERS; i++ )
	{
		if( !g_PlayerInfoList[i].thisplayer )
			continue;
		const int team = g_PlayerExtraInfo[i].teamnumber;
		if( team == TEAM_TERRORIST || team == TEAM_CT )
		{
			csd_ut_joined = true;
			CSD_UT_Play( "prepare3" );
		}
		return;
	}
}
