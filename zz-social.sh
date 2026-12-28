#!/bin/bash
# Mute a player (chat + voice), chat timestamps, microphone indicator, more download connections.
# Its own file, so it does not clash with other pending changes. Runs after the other scripts.
python3 - <<'PY'
def edit(path, old, new):
    s = open(path, errors="surrogateescape").read()
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("social: anchor not found in %s: %r" % (path, old))
    open(path, "w", errors="surrogateescape").write(s.replace(old, new, 1))

E = "xash3d-fwgs/engine/"
M = E + "client/cl_main.c"
edit(M, "int CL_IsDevOverviewMode( void )\n{\n", r'''// muted names, kept as ";name;name;" so the game library can search it too
static CVAR_DEFINE_AUTO( csd_muted, "", FCVAR_ARCHIVE, "muted player names" );

static void CSD_Mute_f( void )
{
	char key[128], list[512];
	const char *found;
	qboolean unmute = !Q_stricmp( Cmd_Argv( 0 ), "unmute_player" );

	if( Cmd_Argc() != 2 )
	{
		Con_Printf( "usage: %s \"name\"\nmuted: %s\n", Cmd_Argv( 0 ), csd_muted.string );
		return;
	}
	Q_snprintf( key, sizeof( key ), ";%s;", Cmd_Argv( 1 ));
	Q_strncpy( list, csd_muted.string, sizeof( list ));
	found = Q_strstr( list, key );

	if( unmute && found )
	{
		char *at = list + ( found - list );
		memmove( at, at + Q_strlen( key ), Q_strlen( at + Q_strlen( key )) + 1 );
	}
	else if( !unmute && !found )
		Q_strncat( list, key, sizeof( list ));

	Cvar_DirectSet( &csd_muted, list );
	Con_Printf( "%s %s\n", unmute ? "unmuted" : "muted", Cmd_Argv( 1 ));
}

qboolean CSD_IsMuted( const char *name )
{
	char key[128];

	if( !name || !name[0] )
		return false;
	Q_snprintf( key, sizeof( key ), ";%s;", name );
	return Q_strstr( csd_muted.string, key ) != NULL;
}

int CL_IsDevOverviewMode( void )
{
''')
edit(M, "\tCvar_RegisterVariable( &dev_overview );\n",
     "\tCvar_RegisterVariable( &dev_overview );\n"
     "\tCvar_RegisterVariable( &csd_muted );\n"
     "\tCmd_AddCommand( \"mute_player\", CSD_Mute_f, \"hide a player's chat and voice\" );\n"
     "\tCmd_AddCommand( \"unmute_player\", CSD_Mute_f, \"hear a muted player again\" );\n")

edit(E + "client/client.h", "int CL_IsDevOverviewMode( void );", "int CL_IsDevOverviewMode( void );\nqboolean CSD_IsMuted( const char *name );")
edit(E + "client/parse/cl_parse.c", "\tVoice_AddIncomingData( idx, received, size, frames );",
     "\tif( CSD_IsMuted( cl.players[idx - 1].name ))\n\t\treturn;\n\n\tVoice_AddIncomingData( idx, received, size, frames );")

V = E + "client/cl_view.c"
s = open(V, errors="surrogateescape").read()
if "CSD_MIC" not in s:
    if '#include "voice.h"' not in s:
        s = s.replace('#include "client.h"\n', '#include "client.h"\n#include "voice.h"\n', 1)
    a = "\t\tCon_DrawVersion();"
    if s.count(a) != 1:
        raise SystemExit("social: version draw not found")
    s = s.replace(a, "\t\tif( voice.is_recording ) // CSD_MIC\n\t\t{\n"
        "\t\t\trgba_t red = { 255, 60, 60, 255 };\n"
        "\t\t\tCon_DrawString( refState.width / 2 - 40, refState.height * 3 / 4, \"MIC ON\", red );\n"
        "\t\t}\n" + a, 1)
    open(V, "w", errors="surrogateescape").write(s)

# the value is saved in config, so this is only the default for new installs
edit(E + "common/http/net_http_xash.c", 'CVAR_DEFINE_AUTO( http_maxconnections, "5"', 'CVAR_DEFINE_AUTO( http_maxconnections, "8"')

S = "cs16-client/cl_dll/saytext.cpp"
head = "void CHudSayText :: SayTextPrint( const char *pszBuf, int iBufSize, int clientIndex )\n{\n"
edit(S, head, head + r'''	// CS-Droid: muted players
	if( clientIndex > 0 && clientIndex <= MAX_PLAYERS )
	{
		GetPlayerInfo( clientIndex, &g_PlayerInfoList[clientIndex] );
		const char *name = g_PlayerInfoList[clientIndex].name;
		if( name && name[0] )
		{
			char key[128];
			snprintf( key, sizeof( key ), ";%s;", name );
			if( strstr( gEngfuncs.pfnGetCvarString( "csd_muted" ), key ))
				return;
		}
	}

	// CS-Droid: hud_saytext_timestamps 1
	static cvar_t *stamps;
	static char stamped[1024];
	if( !stamps )
		stamps = gEngfuncs.pfnRegisterVariable( "hud_saytext_timestamps", "0", FCVAR_ARCHIVE );
	if( stamps->value && pszBuf && *pszBuf )
	{
		time_t now = time( NULL );
		char clock[16] = "";
		strftime( clock, sizeof( clock ), "[%H:%M] ", localtime( &now ));
		const int lead = (unsigned char)pszBuf[0] < 5 ? 1 : 0; // colour byte stays first
		snprintf( stamped, sizeof( stamped ), "%.*s%s%s", lead, pszBuf, clock, pszBuf + lead );
		pszBuf = stamped;
		iBufSize = (int)strlen( stamped );
	}

''')
edit(S, "void CHudSayText :: SayTextPrint(", "#include <time.h>\n\nvoid CHudSayText :: SayTextPrint(")
print("ok social")
PY
