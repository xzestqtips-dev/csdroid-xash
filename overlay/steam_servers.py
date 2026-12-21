# Steam-style "Servers" window: Internet / Favorites / History / Lan tabs,
# CS 1.6 column order, action buttons along the bottom. Run after steam_window.py.
M = "cs16-client/3rdparty/mainui_cpp/"
p = M + "menus/ServerBrowser.cpp"
s = open(p).read()


def once(a, b):
    global s
    assert s.count(a) == 1, a[:70]
    s = s.replace(a, b, 1)


if "LayoutSteam" not in s:
    # Steam column order: Players before Map
    once('\tCOLUMN_MAP,\n\tCOLUMN_PLAYERS,\n', '\tCOLUMN_PLAYERS,\n\tCOLUMN_MAP,\n')
    a = s.index('\tgameList.SetupColumn( COLUMN_NAME,')
    b = s.index('\tgameList.SetupColumn( COLUMN_IP,', a)
    s = s[:a] + '''	gameList.SetupColumn( COLUMN_NAME, "Servers", 0.45f );
	gameList.SetupColumn( COLUMN_PLAYERS, L( "Players" ), 100.0f, true );
	gameList.SetupColumn( COLUMN_MAP, L( "GameUI_Map" ), 0.25f );
	gameList.SetupColumn( COLUMN_PING, "Latency", 120.0f, true );
''' + s[b:]

    once('\tbool KeyUp( int key ) override;\n',
         '\tbool KeyUp( int key ) override;\n\tbool KeyDown( int key ) override;\n'
         '\tvoid ResetView( void );\n\tvoid SelectTab( int tab );\n\tvoid LayoutSteam( void );\n'
         '\tCMenuPicButton *closeButton;\n')

    once('\tAddButton( L( "Done" ), nullptr, PC_DONE,',
         '\tcloseButton = AddButton( L( "Close" ), nullptr, PC_DONE,')

    # Show() = open the window, ResetView() = fill it for the current tab
    once('''void CMenuServerBrowser::Show()
{
	CMenuFramework::Show();
''', '''void CMenuServerBrowser::Show()
{
	CMenuFramework::Show();
	ResetView();
}

void CMenuServerBrowser::ResetView()
{''')
    once('\t\ttabSwitch.Show();\n', '\t\ttabSwitch.Hide(); // the tabs are drawn below\n')
    once('\tRealignButtons();\n\n\t// clear out server table', '\tRealignButtons();\n\tLayoutSteam();\n\n\t// clear out server table')

    a = s.index('	if( m_bLanOnly )\n	{\n		gameList.SetRect( 360, 230, -20, 465 );')
    b = s.index('	// force close all menus', a)
    s = s[:a] + '	LayoutSteam();\n\n' + s[b:]

    once('''/*
=================
UI_Background_Ownerdraw''', '''// ---- Steam layout (virtual units, inside the window the framework draws)
static const char *const steamTabs[] = { "Internet", "Favorites", "History", "Lan" };
#define STEAM_TABS     4
#define STEAM_TAB_LAN  3
#define STEAM_TAB_X    56
#define STEAM_TAB_Y    76
#define STEAM_TAB_W    140
#define STEAM_TAB_H    36

void CMenuServerBrowser::LayoutSteam()
{
	gameList.SetRect( STEAM_TAB_X, STEAM_TAB_Y + STEAM_TAB_H, -STEAM_TAB_X, 500 );
	gameList.VidInit();

	int right = uiStatic.width - STEAM_TAB_X;
	const int w = 140, h = 36, gap = 8;

	struct { CMenuBaseItem *item; int x, y; } place[] =
	{
		{ addServer, STEAM_TAB_X, 668 },
		{ favorite, STEAM_TAB_X + ( w + gap ), 668 },
		{ viewGameInfo, right - w * 3 - gap * 2, 668 },
		{ refresh, right - w * 2 - gap, 668 },
		{ joinGame, right - w, 668 },
		{ closeButton, right - 36, 42 }, // X in the title bar
	};

	for( size_t i = 0; i < V_ARRAYSIZE( place ); i++ )
	{
		if( place[i].item == closeButton )
			closeButton->SetRect( place[i].x, place[i].y, 28, 22 );
		else place[i].item->SetRect( place[i].x, place[i].y, w, h );
		place[i].item->SetCharSize( QM_SMALLFONT );
		place[i].item->VidInit();
	}

	joinGame->szName = "Connect";
	closeButton->szName = "X";
	createGame->Hide(); // CS 1.6 has New Game for this

	// filters under the table; the protocol filter is hidden on the Lan tab
	CMenuBaseItem *filters[] = { &filterPing, &filterEmpty, &filterFull, &filterMap, &filterProtocol };
	int x = STEAM_TAB_X;

	for( size_t i = 0; i < V_ARRAYSIZE( filters ); i++ )
	{
		filters[i]->SetCoord( x, 622 );
		filters[i]->VidInit();
		x += filters[i]->size.w + 10;
	}
}

void CMenuServerBrowser::SelectTab( int tab )
{
	static const int state[] = { 0, 2, 3 }; // tabSwitch: direct, favorites, history

	CancelPings();
	SaveLists();
	ClearList();

	m_bLanOnly = tab == STEAM_TAB_LAN;
	EngFuncs::CvarSetValue( "cl_nat", 0.0f );
	if( !m_bLanOnly )
		tabSwitch.SetState( state[tab] );

	ResetView();

	// query on the next frame
	m_bFullRefresh = true;
	refreshTime = uiStatic.realTime + 100;
}

bool CMenuServerBrowser::KeyDown( int key )
{
	if( UI::Key::IsLeftMouse( key ))
	{
		for( int i = 0; i < STEAM_TABS; i++ )
		{
			if( UI_CursorInRect( m_scPos.x + ( STEAM_TAB_X + i * STEAM_TAB_W ) * uiStatic.scaleX,
				m_scPos.y + STEAM_TAB_Y * uiStatic.scaleY,
				STEAM_TAB_W * uiStatic.scaleX, STEAM_TAB_H * uiStatic.scaleY ))
			{
				SelectTab( i );
				return true;
			}
		}
	}

	return CMenuFramework::KeyDown( key );
}

/*
=================
UI_Background_Ownerdraw''')

    once('''	CMenuFramework::Draw();

	if( uiStatic.realTime > refreshTime )''', '''	CMenuFramework::Draw();

	int current = m_bLanOnly ? STEAM_TAB_LAN : ( tabSwitch.GetState() >= 2 ? tabSwitch.GetState() - 1 : 0 );

	for( int i = 0; i < STEAM_TABS; i++ )
	{
		int x = m_scPos.x + ( STEAM_TAB_X + i * STEAM_TAB_W ) * uiStatic.scaleX;
		int y = m_scPos.y + ( STEAM_TAB_Y + ( i == current ? 0 : 4 )) * uiStatic.scaleY;
		int w = STEAM_TAB_W * uiStatic.scaleX;
		int h = ( STEAM_TAB_H - ( i == current ? 0 : 4 )) * uiStatic.scaleY;

		UI_DrawSteamBevel( x, y, w, h, false, i == current ? STEAM_BG_LIGHT : STEAM_BG );
		UI_DrawString( uiStatic.hDefaultFont, x, y, w, h, steamTabs[i], i == current ? 0xFFFFFFFF : STEAM_TEXT,
			(int)( 18 * uiStatic.scaleY ), QM_CENTER, ETF_NOSIZELIMIT | ETF_FORCECOL );
	}

	if( uiStatic.realTime > refreshTime )''')

    # keep our button text when the favorite button toggles its picture
    open(p, "w").write(s)

    w = M + "controls/Framework.cpp"
    t = open(w).read()
    a = '{ "CMenuServerBrowser", "Find Servers" },'
    assert t.count(a) == 1
    open(w, "w").write(t.replace(a, '{ "CMenuServerBrowser", "Servers" },'))

    # "Find Servers" opens on the Internet tab, as in CS 1.6
    m = M + "menus/Main.cpp"
    t = open(m).read()
    a = "multiPlayer.onReleased = UI_LanGame_Menu;"
    assert t.count(a) == 1
    open(m, "w").write(t.replace(a, "multiPlayer.onReleased = UI_InternetGames_Menu;"))
