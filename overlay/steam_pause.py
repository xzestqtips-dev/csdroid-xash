# Pause menu "Player List" (mute players). Run after steam_menu.py.
import shutil

C = "cs16-client/"
M = C + "3rdparty/mainui_cpp/menus/"
shutil.copy("overlay/menu/CsdPlayerList.cpp", M + "CsdPlayerList.cpp")

def edit(path, pairs):
    s = open(path).read()
    if "csd_pl" in s or "playerList" in s:
        return
    for a, b in pairs:
        assert s.count(a) == 1, (path, a[:60])
        s = s.replace(a, b)
    open(path, "w").write(s)

edit(M + "Main.cpp", [
    ("class CCsdItem : public CMenuAction", "void UI_CsdPlayers_Menu( void );\n\nclass CCsdItem : public CMenuAction"),
    ("\tCCsdLogo logo;\n", "\tCCsdLogo logo;\n\tCCsdItem playerList;\n"),
    ("\tdisconnect.onReleased = VoidCb( &CMenuMain::DisconnectDialogCb );\n",
     "\tdisconnect.onReleased = VoidCb( &CMenuMain::DisconnectDialogCb );\n\n"
     "\tplayerList.SetNameAndStatus( \"Player List\", NULL );\n\tplayerList.onReleased = UI_CsdPlayers_Menu;\n"),
    ("\tAddItem( disconnect );\n", "\tAddItem( playerList );\n\tAddItem( disconnect );\n"),
    ("\tplace( disconnect, connected && !single );\n",
     "\tplace( playerList, connected && !single );\n\tplace( disconnect, connected && !single );\n"),
])

p = C + "cl_dll/hud/scoreboard.cpp"
a = '\tHOOK_COMMAND( gHUD.m_Scoreboard, "+showscores", ShowScores );\n'
edit(p, [
    ('#include "vgui_parser.h"\n', '#include "vgui_parser.h"\n#include "voice_status.h"\n'),
    (a, a + '''
	for( int i = 1; i <= 32; i++ )
	{
		static char names[33][12];
		snprintf( names[i], sizeof( names[i] ), "csd_pl%i", i );
		gEngfuncs.pfnRegisterVariable( names[i], "", 0 );
	}
	gEngfuncs.pfnAddCommand( "csd_players", CSD_Players );
	gEngfuncs.pfnAddCommand( "csd_mute", CSD_Mute );
'''),
])
s = open(p).read()
if "static void CSD_Players" not in s:
    at = s.index("int CHudScoreboard :: Init")  if "int CHudScoreboard :: Init" in s else s.index("int CHudScoreboard::Init")
    s = s[:at] + '''// CS-Droid: player names and voice mute for the pause menu
static void CSD_Players( void )
{
	for( int i = 1; i <= 32; i++ )
	{
		hud_player_info_t info = { 0 };
		char var[12], value[128] = "";

		gEngfuncs.pfnGetPlayerInfo( i, &info );
		if( info.name && info.name[0] && !info.thisplayer )
		{
			bool muted = GetClientVoice() && GetClientVoice()->IsPlayerBlocked( i );
			snprintf( value, sizeof( value ), "%c%s", muted ? '1' : '0', info.name );
		}
		snprintf( var, sizeof( var ), "csd_pl%i", i );
		gEngfuncs.Cvar_Set( var, value );
	}
}

static void CSD_Mute( void )
{
	int i = atoi( gEngfuncs.Cmd_Argv( 1 ));

	if( i >= 1 && i <= 32 && GetClientVoice() )
		GetClientVoice()->SetPlayerBlockedState( i, !GetClientVoice()->IsPlayerBlocked( i ));
	CSD_Players();
}

''' + s[at:]
    open(p, "w").write(s)
