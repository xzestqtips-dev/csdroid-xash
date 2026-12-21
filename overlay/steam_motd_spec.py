# Steam CS 1.6 message of the day window and spectator bars.
# Positions: resource/UI/MOTD.res, Spectator.res, BottomSpectator.res (640x480 layout).
C = "cs16-client/cl_dll/"


def rep(s, a, b):
    assert s.count(a) == 1, a[:60]
    return s.replace(a, b)


# --- MOTD
p = C + "hud/MOTD.cpp"
s = open(p).read()
if "Steam ClientMOTD" not in s:
    start = s.index("int CHudMOTD :: Init( void )")
    msg = s.index("int CHudMOTD :: MsgFunc_MOTD(")
    code = r'''// Steam ClientMOTD
static void MotdClose( void ) { gHUD.m_MOTD.Close(); }
static void MotdUp( void ) { gHUD.m_MOTD.scroll -= 4; }
static void MotdDown( void ) { gHUD.m_MOTD.scroll += 4; }

// 640x480 layout, centred
static float MotdK( void ) { return ScreenHeight / 480.0f; }
static int MotdX( float v ) { return (int)( ScreenWidth * 0.5f + ( v - 320 ) * MotdK() ); }
static int MotdY( float v ) { return (int)( v * MotdK() ); }

static void MotdFrame( float x, float y, float w, float h )
{
	int x1 = MotdX( x ), y1 = MotdY( y ), wide = MotdX( x + w ) - x1, tall = MotdY( y + h ) - y1;

	FillRGBA( x1, y1, wide, 1, 188, 112, 0, 160 );
	FillRGBA( x1, y1 + tall - 1, wide, 1, 188, 112, 0, 160 );
	FillRGBA( x1, y1 + 1, 1, tall - 2, 188, 112, 0, 160 );
	FillRGBA( x1 + wide - 1, y1 + 1, 1, tall - 2, 188, 112, 0, 160 );
}

static void MotdButton( const char *name, const char *cmd, const char *label, float x, float y, float w, float h )
{
	static byte color[4] = { 0, 0, 0, 0 };

	if( g_iMobileAPIVersion )
		gMobileAPI.pfnTouchAddClientButton( name, "*white", cmd,
			MotdX( x ) / (float)ScreenWidth, MotdY( y ) / (float)ScreenHeight,
			MotdX( x + w ) / (float)ScreenWidth, MotdY( y + h ) / (float)ScreenHeight, color, 0, 1.0f, 0 );
}

int CHudMOTD :: Init( void )
{
	gHUD.AddHudElem( this );

	HOOK_MESSAGE( gHUD.m_MOTD, MOTD );
	gEngfuncs.pfnAddCommand( "_motd_close", MotdClose );
	gEngfuncs.pfnAddCommand( "_motd_up", MotdUp );
	gEngfuncs.pfnAddCommand( "_motd_down", MotdDown );

	cl_hide_motd = CVAR_CREATE("cl_hide_motd", "0", FCVAR_ARCHIVE); // hide motd
	m_bButtons = false;
	m_iTeamMenu = 0;
	Reset();

	return 1;
}

int CHudMOTD :: VidInit( void )
{
	// Load sprites here
	return 1;
}

void CHudMOTD :: Reset( void )
{
	if( m_bButtons && g_iMobileAPIVersion )
	{
		gMobileAPI.pfnTouchRemoveButton( "_motd_*" );
		gMobileAPI.pfnTouchSetClientOnly( 0 );
	}
	m_bButtons = false;

	m_iFlags &= ~HUD_DRAW;  // start out inactive
	m_szMOTD.Clear();
	m_iLines = 0;
	m_bShow = false;
	ignoreThisMotd = false;
	scroll = 0;
}

// OK was pressed: now open the team menu that arrived while we were up
void CHudMOTD :: Close( void )
{
	int menu = m_iTeamMenu;

	m_iTeamMenu = 0;
	Reset();

	if( menu )
	{
		char cmd[32];
		snprintf( cmd, sizeof( cmd ), "showvguimenu %d\n", menu );
		gEngfuncs.pfnClientCmd( cmd );
	}
}

int CHudMOTD :: Draw( float fTime )
{
	gHUD.m_iNoConsolePrint &= ~( 1 << 1 );
	if( !m_bShow )
		return 1;

	if( cl_hide_motd->value )
	{
		Close();
		return 1;
	}

	gHUD.m_iNoConsolePrint |= 1 << 1;

	if( !m_bButtons && g_iMobileAPIVersion )
	{
		gMobileAPI.pfnTouchSetClientOnly( 1 );
		MotdButton( "_motd_ok", "_motd_close", "OK", 76, 440 - 76, 128, 28 );
		MotdButton( "_motd_up", "_motd_up", "up", 566, 116, 40, 60 );
		MotdButton( "_motd_down", "_motd_down", "down", 566, 296, 40, 60 );
		m_bButtons = true;
	}

	const int r = 255, g = 176, b = 0;
	int ch = gHUD.GetCharHeight();

	FillRGBABlend( MotdX( 66 ), MotdY( 0 ), MotdX( 618 ) - MotdX( 66 ), MotdY( 448 ), 0, 0, 0, 196 );
	DrawUtils::DrawHudString( MotdX( 76 ), MotdY( 46 ) - ch / 2, MotdX( 608 ),
		gHUD.m_szServerName[0] ? gHUD.m_szServerName : "Counter-Strike", r, g, b );
	FillRGBA( MotdX( 66 ), MotdY( 100 ), MotdX( 618 ) - MotdX( 66 ), 1, 188, 112, 0, 160 );

	// message box, word wrapped
	MotdFrame( 76, 116, 480, 240 );

	const int left = MotdX( 84 ), right = MotdX( 548 ), top = MotdY( 122 ), bottom = MotdY( 350 );
	const int rows = ( bottom - top ) / ( ch > 0 ? ch : 1 );
	const char *text = m_szMOTD.String();
	int line = 0, first = (int)scroll;

	while( *text )
	{
		char buf[256];
		int len = 0, space = -1;

		while( text[len] && text[len] != '\n' && len < (int)sizeof( buf ) - 1 )
		{
			buf[len] = text[len];
			buf[len + 1] = 0;
			// only measure on whole characters
			if(( text[len + 1] & 0xC0 ) != 0x80 && len > 0 && DrawUtils::HudStringLen( buf ) > right - left )
				break;
			if( text[len] == ' ' )
				space = len;
			len++;
		}

		int next = len;
		if( text[len] && text[len] != '\n' )
		{
			if( space > 0 ) { len = space; next = space + 1; }
			else while( len > 1 && ( text[len] & 0xC0 ) == 0x80 ) next = --len;
		}
		else if( text[len] == '\n' )
			next = len + 1;

		memcpy( buf, text, len );
		buf[len] = 0;
		if( len && buf[len - 1] == '\r' )
			buf[len - 1] = 0;

		if( line >= first && line < first + rows )
			DrawUtils::DrawHudString( left, top + ( line - first ) * ch, right, buf, r, g, b );

		text += next > 0 ? next : 1;
		line++;
	}

	int maxScroll = line > rows ? line - rows : 0;
	if( scroll > maxScroll ) scroll = maxScroll;
	if( scroll < 0 ) scroll = 0;

	if( maxScroll )
	{
		DrawUtils::DrawHudString( MotdX( 580 ), MotdY( 140 ), ScreenWidth, "^", r, g, b );
		DrawUtils::DrawHudString( MotdX( 580 ), MotdY( 320 ), ScreenWidth, "v", r, g, b );
	}

	MotdFrame( 76, 364, 128, 20 );
	DrawUtils::DrawHudString( MotdX( 140 ) - DrawUtils::HudStringLen( "OK" ) / 2,
		MotdY( 374 ) - ch / 2, MotdX( 204 ), "OK", r, g, b );

	return 1;
}

'''
    s = s[:start] + code + s[msg:]
    open(p, "w").write(s)

p = C + "hud.h"
s = open(p).read()
if "m_iTeamMenu" not in s:
    s = rep(s, "\tCHudMsgFunc(MOTD);\n", "\tCHudMsgFunc(MOTD);\n\tvoid Close( void );\n\tbool m_bButtons;\n\tint m_iTeamMenu; // team menu waiting for OK\n")
    open(p, "w").write(s)

p = C + "input.cpp"
s = open(p).read()
if "m_MOTD.Close" not in s:
    s = rep(s, "gHUD.m_MOTD.Reset();", "gHUD.m_MOTD.Close();")
    open(p, "w").write(s)

p = C + "menu.cpp"
s = open(p).read()
if "m_iTeamMenu" not in s:
    s = rep(s, "\tShowVGUIMenu(menuType);\n\treturn 1;\n", "\t// Steam shows the message of the day first, the team menu after OK\n\tif( gHUD.m_MOTD.m_bShow && menuType == MENU_TEAM )\n\t\tgHUD.m_MOTD.m_iTeamMenu = menuType;\n\telse ShowVGUIMenu(menuType);\n\treturn 1;\n")
    open(p, "w").write(s)

# --- spectator bars
p = C + "hud/spectator_gui.cpp"
s = open(p).read()
if "Steam spectator" not in s:
    # keep the arrow and tick icons inside the shorter Steam buttons
    s = rep(s, "\t// compute quad position in pixels\n", '''	int limit = tall * 3 / 4;
	if( uploadH > limit && uploadH > 0 )
	{
		uploadW = uploadW * limit / uploadH;
		uploadH = limit;
	}

	// compute quad position in pixels
''')
    s = rep(s, "int align = -1, int r = 255, int g = 255, int b = 255, float alpha = 1.0f, int pad = 15 )",
            "int align = -1, int r = 255, int g = 255, int b = 255, float alpha = 1.0f, int pad = 4 )")

    helpers = r'''// Steam spectator layout, 640x480 units. x from the left, centre or right edge
static int SpecK( float v ) { return (int)( v * ScreenHeight / 480.0f ); }
static int SpecC( float v ) { return ScreenWidth / 2 + SpecK( v ); }
static int SpecR( float v ) { return ScreenWidth - SpecK( v ); }

static void SpecButton( int x, float y, float w, float h, const char *sz, bool highlight = false, bool indent = false )
{
	const int y1 = SpecK( y ), wide = SpecK( w ), tall = SpecK( h );

	FillRGBABlend( x, y1, wide, tall, 0, 0, 0, 196 );
	if( highlight )
		FillRGBABlend( x, y1, wide, tall, 255, 176, 0, 48 );
	FillRGBA( x, y1, wide, 1, 188, 112, 0, 160 );
	FillRGBA( x, y1 + tall - 1, wide, 1, 188, 112, 0, 160 );
	FillRGBA( x, y1 + 1, 1, tall - 2, 188, 112, 0, 160 );
	FillRGBA( x + wide - 1, y1 + 1, 1, tall - 2, 188, 112, 0, 160 );

	if( sz[0] )
		DrawUtils::DrawHudString( x + SpecK( indent ? 22 : 8 ), y1 + ( tall - gHUD.GetCharHeight() ) / 2,
			x + wide, sz, 255, 176, 0 );
}

int CHudSpectatorGui::Draw( float flTime )'''
    a = s.index("int CHudSpectatorGui::Draw( float flTime )")
    b = s.index("void CHudSpectatorGui::CalcAllNeededData( )")
    draw = r'''
{
	if( !g_iUser1 )
	{
		if( m_menuFlags & ROOT_MENU )
		{
			UserCmd_ToggleSpectatorMenu(); // this will remove any submenus;
			m_menuFlags = 0;
		}
		return 1;
	}

	CalcAllNeededData( );

	int r = 255, g = 176, b = 0;
	const int ch = gHUD.GetCharHeight();

	int startpos = 0;
	if( gHUD.m_Spectator.m_pip->value != INSET_OFF ) // pip adjust
	{
		startpos = XRES(gHUD.m_Spectator.m_OverviewData.insetWindowWidth) + XRES(gHUD.m_Spectator.m_OverviewData.insetWindowX);
		startpos *= ScreenWidth / TrueWidth; // hud_scale adjust
	}
	FillRGBABlend( startpos, 0, ScreenWidth - startpos, SpecK( 66 ), 0, 0, 0, 196 );
	FillRGBABlend( 0, SpecK( 413 ), ScreenWidth, ScreenHeight - SpecK( 413 ), 0, 0, 0, 196 );

	if ( gHUD.m_Spectator.m_drawstatus && gHUD.m_Spectator.m_drawstatus->value )
	{
		// the divider moves left if the map name needs the room
		int right = max( SpecK( 56 ), DrawUtils::HudStringLen( label.m_szMap ) + SpecK( 4 ));
		int divX = ScreenWidth - right - SpecK( 8 );
		int row1 = SpecK( 12 ), row2 = row1 + ch;

		FillRGBA( divX, row1, 1, max( SpecK( 30 ), ch * 2 ), 188, 112, 0, 255 );
		DrawUtils::DrawHudString( ScreenWidth - right, row1, ScreenWidth, label.m_szMap, r, g, b );

		if( !m_bBombPlanted )
			DrawUtils::DrawHudString( ScreenWidth - right, row2, ScreenWidth, label.m_szTimer, r, g, b );

		const char *names[2] = { "Counter-Terrorists :", "Terrorists :" };
		int scores[2] = { label.m_iCounterTerrorists, label.m_iTerrorists };

		for( int i = 0; i < 2; i++ )
		{
			char num[16];
			int end = divX - SpecK( 54 ), y = i ? row2 : row1;

			snprintf( num, sizeof( num ), "%d", scores[i] );
			DrawUtils::DrawHudString( end - DrawUtils::HudStringLen( names[i] ), y, divX, names[i], r, g, b );
			DrawUtils::DrawHudString( end + SpecK( 6 ), y, divX, num, r, g, b );
		}
	}

	if( m_menuFlags & ROOT_MENU )
	{
		const bool opts = ( m_menuFlags & MENU_OPTIONS ) != 0, views = ( m_menuFlags & MENU_SPEC_OPTIONS ) != 0;

		SpecButton( SpecK( 5 ), 443, 135, 22, "Options", opts );
		DrawIconOnButton( SpecK( 5 ), SpecK( 443 ), SpecK( 135 ), SpecK( 22 ), opts ? m_hArrowDown : m_hArrowUp, 1, r, g, b );
		SpecButton( SpecC( -175 ), 443, 20, 22, "" );
		DrawIconOnButton( SpecC( -175 ), SpecK( 443 ), SpecK( 20 ), SpecK( 22 ), m_hArrowLeft, 0, r, g, b );
		SpecButton( SpecC( -150 ), 443, 300, 22, "" );
		SpecButton( SpecC( 155 ), 443, 20, 22, "" );
		DrawIconOnButton( SpecC( 155 ), SpecK( 443 ), SpecK( 20 ), SpecK( 22 ), m_hArrowRight, 0, r, g, b );
		SpecButton( SpecR( 140 ), 443, 135, 22, "Camera", views );
		DrawIconOnButton( SpecR( 140 ), SpecK( 443 ), SpecK( 135 ), SpecK( 22 ), views ? m_hArrowDown : m_hArrowUp, 1, r, g, b );

		if( opts )
		{
			const char *item[6] = { "Close", "Help", "Settings", "Picture-in-Picture", "Autodirector", "Show scores" };
			bool on[6] = { false, false, false,
				gHUD.m_Spectator.m_pip && gHUD.m_Spectator.m_pip->value != INSET_OFF,
				gHUD.m_Spectator.m_autoDirector && gHUD.m_Spectator.m_autoDirector->value,
				gHUD.m_Scoreboard.m_bForceDraw || gHUD.m_Scoreboard.m_bShowscoresHeld };

			for( int i = 0; i < 6; i++ )
			{
				float y = 296 + 24 * i;
				SpecButton( SpecK( 5 ), y, 170, 24, item[i], i == 2 && ( m_menuFlags & MENU_OPTIONS_SETTINGS ), true );
				if( on[i] )
					DrawIconOnButton( SpecK( 5 ), SpecK( y ), SpecK( 170 ), SpecK( 24 ), m_hChecked, -1, r, g, b );
			}
		}

		if( opts && ( m_menuFlags & MENU_OPTIONS_SETTINGS ))
		{
			const char *item[4] = { "Chat messages", "Show status", "View cone", "Player names" };
			cvar_t *var[4] = { gHUD.m_Spectator.m_HUD_saytext, gHUD.m_Spectator.m_drawstatus,
				gHUD.m_Spectator.m_drawcone, gHUD.m_Spectator.m_drawnames };

			for( int i = 0; i < 4; i++ )
			{
				float y = 344 + 24 * i;
				SpecButton( SpecK( 175 ), y, 170, 24, item[i], false, true );
				if( var[i] && var[i]->value )
					DrawIconOnButton( SpecK( 175 ), SpecK( y ), SpecK( 170 ), SpecK( 24 ), m_hChecked, -1, r, g, b );
			}
		}

		if( views )
		{
			const char *item[6] = { "Chase Map Overview", "Free Map Overview", "First Person",
				"Free Look", "Free Chase Cam", "Locked Chase Cam" };

			for( int i = 0; i < 6; i++ )
				SpecButton( SpecR( 175 ), 296 + 24 * i, 170, 24, item[i] );
		}
	}

	int iLen = DrawUtils::HudStringLen( label.m_szNameAndHealth );
	GetTeamColor( r, g, b, g_PlayerExtraInfo[ g_iUser2 ].teamnumber );
	DrawUtils::DrawHudString( ScreenWidth / 2 - iLen / 2, SpecK( 454 ) - ch / 2, ScreenWidth,
		label.m_szNameAndHealth, r, g, b );

	return 1;
}

'''
    s = s[:a] + helpers + draw + s[b:]

    # touch areas follow the drawn buttons
    a = s.index("#define PLACE_DEFAULT_SIZE_BUTTON_AT_X_Y")
    head, tail = s[:a], s[a:]
    tail = tail[tail.index("\n") + 1:]
    tail = '''#define SPEC_AT( x, y, w, h ) (x) / (float)ScreenWidth, SpecK( y ) / (float)ScreenHeight, \\
	((x) + SpecK( w )) / (float)ScreenWidth, SpecK( (y) + (h) ) / (float)ScreenHeight
''' + tail
    # main row: a little taller than drawn, for fingers
    tail = rep(tail, "PLACE_DEFAULT_SIZE_BUTTON_AT_X_Y( 0.5f, 8.5f )", "SPEC_AT( SpecK( 5 ), 440, 135, 34 )")
    tail = rep(tail, "XPOS(5.0f), YPOS(8.5f), XPOS(6.0f), YPOS(9.5f)", "SPEC_AT( SpecC( -185 ), 440, 35, 34 )")
    tail = rep(tail, "XPOS(10.0f),YPOS(8.5f), XPOS(11.0f),YPOS(9.5f)", "SPEC_AT( SpecC( 150 ), 440, 35, 34 )")
    tail = rep(tail, "PLACE_DEFAULT_SIZE_BUTTON_AT_X_Y( 11.5f, 8.5f )", "SPEC_AT( SpecR( 140 ), 440, 135, 34 )")
    for i in range(6):
        old = "PLACE_DEFAULT_SIZE_BUTTON_AT_X_Y( 0.5f, %s )" % (2.5 + i)
        tail = rep(tail, old.replace(".5 )", ".5f )"), "SPEC_AT( SpecK( 5 ), %d, 170, 24 )" % (296 + 24 * i))
        tail = rep(tail, "PLACE_DEFAULT_SIZE_BUTTON_AT_X_Y( 11.5f, %.1ff )" % (2.5 + i), "SPEC_AT( SpecR( 175 ), %d, 170, 24 )" % (296 + 24 * i))
    for i in range(4):
        tail = rep(tail, "PLACE_DEFAULT_SIZE_BUTTON_AT_X_Y( 4.5f, %.1ff )" % (4.5 + i), "SPEC_AT( SpecK( 175 ), %d, 170, 24 )" % (344 + 24 * i))
    # so closing the settings list removes all four of its buttons
    for n in ("chat_msgs", "draw_cones", "draw_names"):
        tail = rep(tail, '"_spec_opt_%s"' % n, '"_spec_opt_set_%s"' % n)
    open(p, "w").write(head + tail)
