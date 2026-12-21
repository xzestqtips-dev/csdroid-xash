// Steam CS 1.6 "Create Server" dialog: a movable window over the main menu
// with Server / Game / CPU Player Options tabs.
#include "Framework.h"
#include "Field.h"
#include "YesNoMessageBox.h"
#include "keydefs.h"
#include "Utils.h"

namespace
{
// all layout is in virtual units (screen is 768 high), relative to the window
const int WIN_W = 580, WIN_H = 690, TITLE_H = 44;

enum { TAB_SERVER, TAB_GAME, TAB_BOTS, TAB_COUNT };
enum { COMBO_NONE = -1, COMBO_MAP, COMBO_TEAM, COMBO_CHATTER };

struct Num { const char *label, *cvar, *def; };
const Num kNums[] =
{
	{ "Time limit (minutes)", "mp_timelimit", "0" },
	{ "Win limit (rounds)", "mp_winlimit", "0" },
	{ "Round time (minutes)", "mp_roundtime", "5" },
	{ "Freeze time (seconds)", "mp_freezetime", "6" },
	{ "Buy time (minutes)", "mp_buytime", "1.5" },
	{ "Starting money", "mp_startmoney", "800" },
	{ "C4 timer (seconds)", "mp_c4timer", "35" },
};
const int NUM_COUNT = 7;

struct Box { const char *label, *cvar; bool def; int tab, x, y; };
const Box kBoxes[] =
{
	{ "Include CPU players in this game", NULL, true, TAB_SERVER, 30, 180 },
	{ "Friendly fire", "mp_friendlyfire", false, TAB_GAME, 30, 470 },
	{ "Footsteps", "mp_footsteps", true, TAB_GAME, 300, 470 },
	{ "Auto team balance", "mp_autoteambalance", true, TAB_GAME, 30, 510 },
	{ "Flashlight", "mp_flashlight", false, TAB_GAME, 300, 510 },
	{ "Join only after a human has joined", "bot_join_after_player", true, TAB_BOTS, 30, 226 },
	{ "Defer goals to human teammates", "bot_defer_to_human", false, TAB_BOTS, 30, 264 },
	{ "Go rogue", "bot_allow_rogues", true, TAB_BOTS, 30, 302 },
	{ "Pistols", "bot_allow_pistols", true, TAB_BOTS, 30, 390 },
	{ "Shotguns", "bot_allow_shotguns", true, TAB_BOTS, 300, 390 },
	{ "Sub machine guns", "bot_allow_sub_machine_guns", true, TAB_BOTS, 30, 428 },
	{ "Rifles", "bot_allow_rifles", true, TAB_BOTS, 300, 428 },
	{ "Machine guns", "bot_allow_machine_guns", true, TAB_BOTS, 30, 466 },
	{ "Grenades", "bot_allow_grenades", true, TAB_BOTS, 300, 466 },
	{ "Sniper rifles", "bot_allow_snipers", true, TAB_BOTS, 30, 504 },
	{ "Tactical shield", "bot_allow_shield", true, TAB_BOTS, 300, 504 },
};
const int BOX_COUNT = sizeof( kBoxes ) / sizeof( kBoxes[0] );

const char * const kDiff[] = { "Easy", "Normal", "Hard", "Expert" };
const char * const kTeamText[] = { "Any", "Terrorist", "Counter-Terrorist" };
const char * const kTeamValue[] = { "any", "T", "CT" };
const char * const kChatterText[] = { "Normal", "Minimal", "Radio only", "Off" };
const char * const kChatterValue[] = { "normal", "minimal", "radio", "off" };

const int LIST_X = 150, LIST_W = 390, ROW_H = 38, LIST_ROWS = 10;

struct MapName { char name[64]; };

static const char *CvarOr( const char *name, const char *def )
{
	const char *v = EngFuncs::GetCvarString( name );
	return ( v && v[0] ) ? v : def;
}

// keep user text from breaking out of a quoted console command
static void Clean( char *out, const char *in, size_t len )
{
	size_t n = 0;
	for( ; *in && n + 1 < len; in++ )
		if( *in != '"' && *in != ';' && *in != '\n' )
			out[n++] = *in;
	out[n] = 0;
}

class CCsdNewGame : public CMenuBaseWindow
{
public:
	CCsdNewGame() : CMenuBaseWindow( "CCsdNewGame" ) { }

	void Show() override;
	void Draw() override;
	bool KeyDown( int key ) override;
	bool KeyUp( int key ) override;

private:
	void _Init() override;
	void _VidInit() override;

	void LoadMaps();
	void LoadValues();
	void Start();
	void TryStart();
	void ShowFields();

	// screen-space helpers
	int X( int v ) { return m_scPos.x + (int)( v * uiStatic.scaleX ); }
	int Y( int v ) { return m_scPos.y + (int)( v * uiStatic.scaleY ); }
	int W( int v ) { return (int)( v * uiStatic.scaleX ); }
	int H( int v ) { return (int)( v * uiStatic.scaleY ); }
	bool Over( int x, int y, int w, int h ) { return UI_CursorInRect( X( x ), Y( y ), W( w ), H( h )); }
	void Text( int x, int y, int w, int h, const char *s, unsigned int col, int just = QM_LEFT )
	{
		UI_DrawString( uiStatic.hDefaultFont, X( x ), Y( y ), W( w ), H( h ), s, col, H( 20 ),
			just, ETF_NOSIZELIMIT | ETF_FORCECOL );
	}
	void Panel( int x, int y, int w, int h, bool sunken, unsigned int fill )
	{
		UI_DrawSteamBevel( X( x ), Y( y ), W( w ), H( h ), sunken, fill );
	}
	void Button( int x, int y, int w, int h, const char *s )
	{
		Panel( x, y, w, h, false, Over( x, y, w, h ) ? STEAM_BG_LIGHT : STEAM_BG );
		Text( x, y, w, h, s, STEAM_TEXT, QM_CENTER );
	}
	void Combo( int y, const char *value )
	{
		Panel( LIST_X, y, LIST_W, 36, true, STEAM_BG_DARK );
		Text( LIST_X + 10, y, LIST_W - 50, 36, value, STEAM_TEXT );
		Text( LIST_X + LIST_W - 36, y, 30, 36, "v", STEAM_TEXT, QM_CENTER );
	}

	int ComboCount() { return m_combo == COMBO_MAP ? m_maps.Count() : ( m_combo == COMBO_TEAM ? 3 : 4 ); }
	const char *ComboText( int i )
	{
		if( m_combo == COMBO_MAP ) return m_maps[i].name;
		return m_combo == COMBO_TEAM ? kTeamText[i] : kChatterText[i];
	}
	int ComboY() { return m_combo == COMBO_MAP ? 142 : ( m_combo == COMBO_TEAM ? 214 : 130 ); }
	int ComboRows() { int n = ComboCount(); return n < LIST_ROWS ? n : LIST_ROWS; }
	void OpenCombo( int which, int selected )
	{
		m_combo = which;
		int max = ComboCount() - ComboRows();
		m_scroll = bound( 0, selected - 3, max < 0 ? 0 : max );
		m_listDown = false;
		ShowFields();
	}

	CMenuField m_botCount, m_prefix, m_hostName, m_maxPlayers, m_password;
	CMenuField m_num[NUM_COUNT];
	CMenuYesNoMessageBox m_confirm;
	CUtlVector<MapName> m_maps;

	bool m_checked[BOX_COUNT];
	int m_tab, m_combo, m_map, m_team, m_chatter, m_diff;
	int m_scroll, m_scrollStart, m_downY;
	int m_offX, m_offY, m_dragX, m_dragY;
	bool m_listDown, m_dragging, m_loaded;
};

void CCsdNewGame::_Init()
{
	m_tab = TAB_SERVER;
	m_combo = COMBO_NONE;
	m_map = m_team = m_chatter = m_diff = 0;
	m_offX = m_offY = 0;
	m_dragging = m_listDown = m_loaded = false;

	CMenuField *fields[] = { &m_botCount, &m_prefix, &m_hostName, &m_maxPlayers, &m_password };
	for( int i = 0; i < 5; i++ )
	{
		fields[i]->szName = "";
		AddItem( *fields[i] );
	}
	for( int i = 0; i < NUM_COUNT; i++ )
	{
		m_num[i].szName = "";
		m_num[i].iMaxLength = 6;
		AddItem( m_num[i] );
	}

	m_botCount.iMaxLength = m_maxPlayers.iMaxLength = 3;
	m_botCount.bNumbersOnly = m_maxPlayers.bNumbersOnly = true;
	m_prefix.iMaxLength = 16;
	m_hostName.iMaxLength = 28;
	m_password.iMaxLength = 16;
	m_password.bHideInput = true;

	m_confirm.SetMessage( "Starting a new game will exit any current game, OK to exit?" );
	m_confirm.onPositive = VoidCb( &CCsdNewGame::Start );
	m_confirm.Link( this );
}

void CCsdNewGame::_VidInit()
{
	pos.x = uiStatic.xOffset + ( uiStatic.width - WIN_W ) / 2 + m_offX;
	pos.y = uiStatic.yOffset + ( 768 - WIN_H ) / 2 + m_offY;
	size.w = WIN_W;
	size.h = WIN_H;

	m_botCount.SetRect( 400, 224, 140, 34 );
	m_prefix.SetRect( LIST_X, 136, LIST_W, 34 );
	m_hostName.SetRect( 260, 96, 290, 32 );
	m_maxPlayers.SetRect( 420, 132, 130, 32 );
	m_password.SetRect( 260, 168, 290, 32 );
	for( int i = 0; i < NUM_COUNT; i++ )
		m_num[i].SetRect( 420, 206 + i * 37, 130, 32 );

	CalcPosition();
	CalcSizes();
}

void CCsdNewGame::ShowFields()
{
	bool open = m_combo == COMBO_NONE;

	m_botCount.SetVisibility( open && m_tab == TAB_SERVER );
	m_prefix.SetVisibility( open && m_tab == TAB_BOTS );
	m_hostName.SetVisibility( open && m_tab == TAB_GAME );
	m_maxPlayers.SetVisibility( open && m_tab == TAB_GAME );
	m_password.SetVisibility( open && m_tab == TAB_GAME );
	for( int i = 0; i < NUM_COUNT; i++ )
		m_num[i].SetVisibility( open && m_tab == TAB_GAME );
}

void CCsdNewGame::LoadMaps()
{
	char *file, token[1024];

	m_maps.RemoveAll();
	MapName random;
	Q_strncpy( random.name, "< Random Map >", sizeof( random.name ));
	m_maps.AddToTail( random );

	if( !EngFuncs::CreateMapsList( true ) || !( file = (char *)EngFuncs::COM_LoadFile( "maps.lst", NULL )))
		return;

	char *p = file;
	while(( p = EngFuncs::COM_ParseFile( p, token, sizeof( token ))) != NULL )
	{
		MapName map;
		Q_strncpy( map.name, token, sizeof( map.name ));
		p = EngFuncs::COM_ParseFile( p, token, sizeof( token )); // map title
		if( strncmp( map.name, "tr_", 3 ))
			m_maps.AddToTail( map );
		if( !p ) break;
	}
	EngFuncs::COM_FreeFile( file );
}

void CCsdNewGame::LoadValues()
{
	m_botCount.SetBuffer( CvarOr( "bot_quota", "9" ));
	if( atoi( m_botCount.GetBuffer( )) <= 0 )
		m_botCount.SetBuffer( "9" );
	m_prefix.SetBuffer( CvarOr( "bot_prefix", "" ));
	m_hostName.SetBuffer( CvarOr( "hostname", "Counter-Strike 1.6" ));
	m_maxPlayers.SetBuffer( CvarOr( "maxplayers", "16" ));
	if( atoi( m_maxPlayers.GetBuffer( )) < 2 )
		m_maxPlayers.SetBuffer( "16" );
	m_password.SetBuffer( CvarOr( "sv_password", "" ));
	for( int i = 0; i < NUM_COUNT; i++ )
		m_num[i].SetBuffer( CvarOr( kNums[i].cvar, kNums[i].def ));

	for( int i = 0; i < BOX_COUNT; i++ )
		m_checked[i] = kBoxes[i].cvar ? atoi( CvarOr( kBoxes[i].cvar, kBoxes[i].def ? "1" : "0" )) != 0 : kBoxes[i].def;

	m_diff = bound( 0, atoi( CvarOr( "bot_difficulty", "1" )), 3 );
	for( int i = 0; i < 3; i++ )
		if( !stricmp( CvarOr( "bot_join_team", "any" ), kTeamValue[i] )) m_team = i;
	for( int i = 0; i < 4; i++ )
		if( !stricmp( CvarOr( "bot_chatter", "normal" ), kChatterValue[i] )) m_chatter = i;
}

void CCsdNewGame::Show()
{
	CMenuBaseWindow::Show();

	LoadMaps();
	if( m_map >= m_maps.Count( ))
		m_map = 0;

	if( !m_loaded ) // keep the choices while the app is running
	{
		LoadValues();
		m_loaded = true;
	}

	m_combo = COMBO_NONE;
	m_dragging = false;
	ShowFields();
}

void CCsdNewGame::Draw()
{
	if( m_dragging )
	{
		int dx = (int)(( uiStatic.cursorX - m_dragX ) / uiStatic.scaleX );
		int dy = (int)(( uiStatic.cursorY - m_dragY ) / uiStatic.scaleY );

		if( dx || dy )
		{
			// the title bar always stays reachable
			int homeX = ( uiStatic.width - WIN_W ) / 2, homeY = ( 768 - WIN_H ) / 2;
			int newX = bound( -homeX - WIN_W / 2, m_offX + dx, homeX + WIN_W / 2 );
			int newY = bound( -homeY, m_offY + dy, 768 - TITLE_H - homeY );
			pos.x += newX - m_offX;
			pos.y += newY - m_offY;
			m_offX = newX;
			m_offY = newY;
			m_dragX = uiStatic.cursorX;
			m_dragY = uiStatic.cursorY;
			CalcPosition();
			CalcItemsPositions();
		}
	}

	// window and title bar
	Panel( 0, 0, WIN_W, WIN_H, false, STEAM_BG );
	Text( 16, 0, WIN_W - 70, TITLE_H, "Create Server", STEAM_TEXT );
	Button( WIN_W - 42, 6, 34, 32, "X" );

	// tabs, then the page under them
	static const char * const tabs[] = { "Server", "Game", "CPU Player Options" };
	static const int tabX[] = { 12, 132, 232 }, tabW[] = { 120, 100, 250 };
	Panel( 12, 86, WIN_W - 24, 536, false, STEAM_BG );
	for( int i = 0; i < TAB_COUNT; i++ )
	{
		int top = i == m_tab ? 48 : 54;
		Panel( tabX[i], top, tabW[i], 88 - top, false, STEAM_BG );
		if( i == m_tab )
			UI_FillRect( X( tabX[i] + 2 ), Y( 84 ), W( tabW[i] - 4 ), H( 6 ), STEAM_BG );
		Text( tabX[i], top, tabW[i], 88 - top, tabs[i], i == m_tab ? 0xFFFFFFFF : STEAM_TEXT, QM_CENTER );
	}

	if( m_tab == TAB_SERVER )
	{
		Text( 30, 106, 110, 36, "Map", STEAM_TEXT );
		Combo( 106, m_maps.Count() ? m_maps[m_map].name : "" );
		UI_FillRect( X( 30 ), Y( 160 ), W( WIN_W - 60 ), H( 2 ), STEAM_BORDER_DK );
		Text( 60, 224, 300, 34, "Number of CPU players", STEAM_TEXT );
		Text( 60, 278, 300, 34, "Difficulty", STEAM_TEXT );
		for( int i = 0; i < 4; i++ )
		{
			int y = 318 + i * 40;
			Panel( 90, y + 7, 22, 22, true, STEAM_BG_DARK );
			if( m_diff == i )
				UI_FillRect( X( 96 ), Y( y + 13 ), W( 10 ), H( 10 ), STEAM_TEXT_SEL );
			Text( 124, y, 200, 36, kDiff[i], STEAM_TEXT );
		}
	}
	else if( m_tab == TAB_GAME )
	{
		Text( 30, 96, 220, 32, "Server name", STEAM_TEXT );
		Text( 30, 132, 300, 32, "Max players", STEAM_TEXT );
		Text( 30, 168, 220, 32, "Password", STEAM_TEXT );
		for( int i = 0; i < NUM_COUNT; i++ )
			Text( 30, 206 + i * 37, 370, 32, kNums[i].label, STEAM_TEXT );
	}
	else
	{
		Text( 30, 136, 110, 34, "Name prefix", STEAM_TEXT );
		Text( 30, 178, 110, 36, "Join team", STEAM_TEXT );
		Combo( 178, kTeamText[m_team] );
		Text( 30, 100, 110, 30, "Chatter", STEAM_TEXT );
		Panel( LIST_X, 98, LIST_W, 32, true, STEAM_BG_DARK );
		Text( LIST_X + 10, 98, LIST_W - 50, 32, kChatterText[m_chatter], STEAM_TEXT );
		Text( LIST_X + LIST_W - 36, 98, 30, 32, "v", STEAM_TEXT, QM_CENTER );
		Text( 30, 346, 300, 32, "Allow weapons:", STEAM_TEXT );
	}

	for( int i = 0; i < BOX_COUNT; i++ )
	{
		const Box &b = kBoxes[i];
		if( b.tab != m_tab )
			continue;
		Panel( b.x, b.y + 6, 24, 24, true, STEAM_BG_DARK );
		if( m_checked[i] )
			UI_FillRect( X( b.x + 6 ), Y( b.y + 12 ), W( 12 ), H( 12 ), STEAM_TEXT_SEL );
		Text( b.x + 34, b.y, 400, 36, b.label, STEAM_TEXT );
	}

	Button( 318, 636, 120, 40, "Start" );
	Button( 448, 636, 120, 40, "Cancel" );

	CMenuBaseWindow::Draw(); // text fields

	if( m_combo != COMBO_NONE )
	{
		int top = ComboY(), rows = ComboRows();

		if( m_listDown ) // drag to scroll
		{
			int max = ComboCount() - rows;
			int moved = ( m_downY - uiStatic.cursorY ) / ( H( ROW_H ) > 0 ? H( ROW_H ) : 1 );
			m_scroll = bound( 0, m_scrollStart + moved, max < 0 ? 0 : max );
		}

		Panel( LIST_X, top, LIST_W, rows * ROW_H + 4, false, STEAM_BG_DARK );
		for( int i = 0; i < rows; i++ )
		{
			int y = top + 2 + i * ROW_H;
			if( Over( LIST_X, y, LIST_W, ROW_H ))
				UI_FillRect( X( LIST_X + 2 ), Y( y ), W( LIST_W - 4 ), H( ROW_H ), STEAM_BG_LIGHT );
			Text( LIST_X + 10, y, LIST_W - 40, ROW_H, ComboText( m_scroll + i ), STEAM_TEXT );
		}
		if( ComboCount() > rows ) // scrollbar
		{
			int h = rows * ROW_H, thumb = h * rows / ComboCount();
			UI_FillRect( X( LIST_X + LIST_W - 12 ), Y( top + 2 + ( h - thumb ) * m_scroll / ( ComboCount() - rows )),
				W( 8 ), H( thumb ), STEAM_BORDER_LT );
		}
	}
}

bool CCsdNewGame::KeyDown( int key )
{
	if( UI::Key::IsEscape( key ) && m_combo != COMBO_NONE )
	{
		m_combo = COMBO_NONE;
		ShowFields();
		return true;
	}

	if( !UI::Key::IsLeftMouse( key ))
		return CMenuBaseWindow::KeyDown( key );

	if( m_combo != COMBO_NONE )
	{
		if( Over( LIST_X, ComboY(), LIST_W, ComboRows() * ROW_H + 4 ))
		{
			m_listDown = true;
			m_downY = uiStatic.cursorY;
			m_scrollStart = m_scroll;
		}
		else
		{
			m_combo = COMBO_NONE;
			ShowFields();
		}
		return true;
	}

	if( Over( WIN_W - 42, 6, 34, 32 ) || Over( 448, 636, 120, 40 ))
	{
		Hide();
		return true;
	}

	if( Over( 0, 0, WIN_W, TITLE_H ))
	{
		m_dragging = true;
		m_dragX = uiStatic.cursorX;
		m_dragY = uiStatic.cursorY;
		return true;
	}

	if( Over( 318, 636, 120, 40 ))
	{
		TryStart();
		return true;
	}

	static const int tabX[] = { 12, 132, 232 }, tabW[] = { 120, 100, 250 };
	for( int i = 0; i < TAB_COUNT; i++ )
	{
		if( Over( tabX[i], 48, tabW[i], 40 ))
		{
			m_tab = i;
			ShowFields();
			return true;
		}
	}

	for( int i = 0; i < BOX_COUNT; i++ )
	{
		if( kBoxes[i].tab == m_tab && Over( kBoxes[i].x, kBoxes[i].y, 260, 36 ))
		{
			m_checked[i] = !m_checked[i];
			return true;
		}
	}

	if( m_tab == TAB_SERVER )
	{
		if( Over( LIST_X, 106, LIST_W, 36 ))
		{
			OpenCombo( COMBO_MAP, m_map );
			return true;
		}
		for( int i = 0; i < 4; i++ )
		{
			if( Over( 90, 318 + i * 40, 240, 36 ))
			{
				m_diff = i;
				return true;
			}
		}
	}
	else if( m_tab == TAB_BOTS )
	{
		if( Over( LIST_X, 178, LIST_W, 36 ))
		{
			OpenCombo( COMBO_TEAM, m_team );
			return true;
		}
		if( Over( LIST_X, 98, LIST_W, 32 ))
		{
			OpenCombo( COMBO_CHATTER, m_chatter );
			return true;
		}
	}

	return CMenuBaseWindow::KeyDown( key );
}

bool CCsdNewGame::KeyUp( int key )
{
	if( UI::Key::IsLeftMouse( key ))
	{
		m_dragging = false;

		if( m_combo != COMBO_NONE && m_listDown )
		{
			m_listDown = false;
			int move = uiStatic.cursorY - m_downY;
			if( move < 0 ) move = -move;

			// a tap picks a row, a drag only scrolls
			if( move < H( ROW_H ) / 2 && H( ROW_H ) > 0 )
			{
				int row = ( uiStatic.cursorY - Y( ComboY() + 2 )) / H( ROW_H );
				if( row >= 0 && row < ComboRows( ))
				{
					int pick = m_scroll + row;
					if( m_combo == COMBO_MAP ) m_map = pick;
					else if( m_combo == COMBO_TEAM ) m_team = pick;
					else m_chatter = pick;
					m_combo = COMBO_NONE;
					ShowFields();
				}
			}
			return true;
		}
	}

	return CMenuBaseWindow::KeyUp( key );
}

void CCsdNewGame::TryStart()
{
	if( CL_IsActive( ))
		m_confirm.Show();
	else
		Start();
}

void CCsdNewGame::Start()
{
	int map = m_map;
	if( map == 0 )
	{
		if( m_maps.Count() < 2 ) return;
		map = EngFuncs::RandomLong( 1, m_maps.Count() - 1 );
	}

	const char *mapName = m_maps[map].name;
	if( !EngFuncs::IsMapValid( mapName ))
		return;

	int players = atoi( m_maxPlayers.GetBuffer( ));
	if( players < 2 || players > MAX_CLIENTS )
	{
		UI_ShowMessageBox( "Max players must be from 2 to 32." );
		return;
	}

	if( EngFuncs::GetCvarFloat( "host_serverstate" ))
		EngFuncs::HostEndGame( "starting new server" );

	char text[64];
	EngFuncs::CvarSetValue( "deathmatch", 1.0f );
	Clean( text, m_hostName.GetBuffer(), sizeof( text ));
	EngFuncs::CvarSetString( "hostname", text );
	Clean( text, m_password.GetBuffer(), sizeof( text ));
	EngFuncs::CvarSetString( "sv_password", text );

	EngFuncs::PlayBackgroundTrack( NULL, NULL );

	char cmd[512];
	snprintf( cmd, sizeof( cmd ), "exec %s\n", EngFuncs::GetCvarString( "lservercfgfile" ));
	EngFuncs::ClientCmd( true, cmd );

	// "set" keeps the value until the game library registers the cvar
	for( int i = 0; i < NUM_COUNT; i++ )
	{
		Clean( text, m_num[i].GetBuffer(), sizeof( text ));
		snprintf( cmd, sizeof( cmd ), "set %s \"%s\"\n", kNums[i].cvar, text );
		EngFuncs::ClientCmd( false, cmd );
	}
	for( int i = 0; i < BOX_COUNT; i++ )
	{
		if( !kBoxes[i].cvar ) continue;
		snprintf( cmd, sizeof( cmd ), "set %s %d\n", kBoxes[i].cvar, m_checked[i] ? 1 : 0 );
		EngFuncs::ClientCmd( false, cmd );
	}

	bool bots = m_checked[0];
	int count = bots ? bound( 0, atoi( m_botCount.GetBuffer( )), players - 1 ) : 0;
	Clean( text, m_prefix.GetBuffer(), sizeof( text ));
	snprintf( cmd, sizeof( cmd ),
		"set bot_enable %d\nset bot_quota %d\nset bot_difficulty %d\nset bot_join_team %s\nset bot_chatter %s\nset bot_prefix \"%s\"\n",
		bots ? 1 : 0, count, m_diff, kTeamValue[m_team], kChatterValue[m_chatter], text );
	EngFuncs::ClientCmd( false, cmd );

	char safeMap[256];
	Com_EscapeCommand( safeMap, mapName, sizeof( safeMap ));
	snprintf( cmd, sizeof( cmd ), "disconnect;menu_connectionprogress localserver;wait;wait;wait;maxplayers %i;latch;map %s\n",
		players, safeMap );

	Hide();
	EngFuncs::ClientCmd( false, cmd );
}
}

ADD_MENU( menu_csd_newgame, CCsdNewGame, UI_CsdNewGame_Menu );
