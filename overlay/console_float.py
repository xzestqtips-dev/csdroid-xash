# CS-Droid: the Steam-style console as a floating window over the game.
# - in a match the window stays on screen and the game keeps running and taking touches
# - taps inside the window go to the window (type, Submit, scroll, drag the title bar to move,
#   drag the corner grip to resize); taps anywhere else go to the game as usual
# - the toggle command opens it, ONLY the X button hides it
# Outside a match (menu, loading) the console is the normal full-screen one.
# Run after console_steam.py, from the directory that holds xash3d-fwgs/.
E = "xash3d-fwgs/engine/client/"

def load(n):
    return open(E + n, newline="").read()

def save(n, s):
    open(E + n, "w", newline="").write(s)

def rep(s, a, b, count=1):
    assert s.count(a) == count, (a, s.count(a))
    return s.replace(a, b)

s = load("console.c")
if "con_floatfocus" not in s:
    # ---- state + helpers, right after Con_SteamOn ----
    s = rep(s, "static qboolean Con_SteamOn( void )\n{\n\treturn con_steam.value && con_steamfont.valid && refState.width > 0;\n}\n",
"""static qboolean Con_SteamOn( void )
{
	return con_steam.value && con_steamfont.valid && refState.width > 0;
}

// ---- CS-Droid: floating console window ----
static qboolean con_float;\t\t// window is open over the game
static qboolean con_floatfocus;\t// soft keyboard types into it
static int con_floatfinger = -1;\t// finger that started on the window
static int con_floatmode;\t\t// 1 title drag, 2 grip resize, 3 scroll history, 4 close, 5 submit, 6 tap to type, 7 popup entry
static int con_floatlasty;

static qboolean Con_FloatShown( void )
{
	return con_float && Con_SteamOn( ) && host.allow_console && cls.state == ca_active
		&& cls.key_dest == key_game && !Con_BackgroundMapActive( );
}

static void Con_FloatOpen( void )
{
\tcon_float = true;
\tcon_floatfocus = true;
\tKey_EnableTextInput( true, true );
}

// the window or the full-screen console is on screen
static qboolean Con_Showing( void )
{
	return cls.key_dest == key_console || Con_FloatShown( );
}

// the input line is being typed into
static qboolean Con_Typing( void )
{
	return cls.key_dest == key_console || ( Con_FloatShown( ) && con_floatfocus );
}
""")

    # ---- toggle: open the window in a match, keep the old behaviour elsewhere ----
    # (Con_ToggleConsole_f comes before the Steam code, so it only calls forward-declared functions)
    s = rep(s, "void Con_ToggleConsole_f( void )\n{", "static qboolean Con_SteamOn( void );\nstatic void Con_FloatOpen( void );\n\nvoid Con_ToggleConsole_f( void )\n{")
    s = rep(s, "\tCon_ClearTyping();\n\tCon_ClearNotify();\n\n\tif( cls.key_dest == key_console )\n\t{\n\t\t// closing console",
"""\t// CS-Droid: in a match the Steam console is a floating window. The toggle only opens it;
\t// the X button is the way to hide it, and the game keeps running underneath
\tif( cls.state == ca_active && cls.key_dest == key_game && Con_SteamOn( ) && !Con_BackgroundMapActive( ))
\t{
\t\tCon_FloatOpen( );
\t\treturn;
\t}

\tCon_ClearTyping();
\tCon_ClearNotify();

\tif( cls.key_dest == key_console )
\t{
\t\t// closing console""")

    # ---- drawing and input line while floating ----
    s = rep(s, "\tif( !host.allow_console || cls.key_dest != key_console )\n\t\treturn 0; // none visible\n",
"""\tif( Con_FloatShown( ))
\t\treturn refState.height >> 1;

\tif( !host.allow_console || cls.key_dest != key_console )
\t\treturn 0; // none visible
""")
    s = rep(s, "\tif( Con_SteamOn( ) && cls.key_dest == key_console )\n\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, x + curPos",
            "\tif( Con_SteamOn( ) && Con_Typing( ))\n\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, x + curPos")
    s = rep(s, "\tif( cls.key_dest != key_console )\n\t\treturn;\n\n\t// while cycling with Tab",
            "\tif( !Con_Typing( ))\n\t\treturn;\n\n\t// while cycling with Tab")
    s = rep(s, "\t// don't draw anything (always draw if not active)\n\tif( cls.key_dest != key_console || !con.curFont )",
            "\t// don't draw anything (always draw if not active)\n\tif( !Con_Showing( ) || !con.curFont )")
    s = rep(s, "static void Con_DrawButtons( const wrect_t *safe )\n{\n\tif( cls.key_dest != key_console || !con.curFont )",
            "static void Con_DrawButtons( const wrect_t *safe )\n{\n\tif( !Con_Showing( ) || !con.curFont )")

    # keyboard avoidance uses the entry box of the window
    s = rep(s, "\tif( !con.curFont )\n\t\treturn false;\n\n\tif( cls.key_dest == key_console )\n\t{\n\t\tint lines = Con_DestHeight();\n",
"""\tif( !con.curFont )
\t\treturn false;

\tif( Con_FloatShown( ) && con_floatfocus )
\t{
\t\t*x = cst.entry.left;
\t\t*y = cst.entry.top;
\t\t*w = cst.entry.right - cst.entry.left;
\t\t*h = cst.entry.bottom - cst.entry.top;
\t\treturn true;
\t}

\tif( cls.key_dest == key_console )
\t{
\t\tint lines = Con_DestHeight();
""")

    # window closes when the match ends
    s = rep(s, "\tCon_SetColor( );\n\n\tcon.showlines = Con_DestHeight();",
"""\tif( cls.state != ca_active && con_float )
\t{
\t\tcon_float = false;
\t\tcon_floatfocus = false;
\t\tcon_floatfinger = -1;
\t}

\tCon_SetColor( );

\tcon.showlines = Con_DestHeight();""")

    # ---- touch / key / char entry points, before Con_MouseMove ----
    s = rep(s, "/*\n================\nCon_MouseMove\n\n================\n*/\nvoid Con_MouseMove( int x, int y )",
"""// ---- CS-Droid: floating console window input ----
static void Con_FloatClose( void )
{
	con_float = false;
	con_floatfocus = false;
	con_floatfinger = -1;
	cs_drag = 0;
	Key_EnableTextInput( false, false );
}

static void Con_FloatFocus( void )
{
	con_floatfocus = true;
	Key_EnableTextInput( true, true );
}

qboolean Con_FloatActive( void )
{
	return Con_FloatShown( );
}

// finger events, in screen pixels. Returns true when the window used the event
qboolean Con_FloatTouch( int type, int finger, int x, int y )
{
	if( !Con_FloatShown( ))
	{
		con_floatfinger = -1;
		return false;
	}

	if( type == 0 ) // down
	{
		int match = Con_MatchAt( x, y );

		if( con_floatfinger != -1 )
			return CS_In( &cst.win, x, y ); // second finger on the window: ignore, don't reach the game

		if( match < 0 && !CS_In( &cst.win, x, y ))
		{
			// a tap on the game: stop typing, the game gets the touch
			if( con_floatfocus )
			{
				con_floatfocus = false;
				Key_EnableTextInput( false, false );
			}
			return false;
		}

		con_floatfinger = finger;
		con_floatlasty = y;
		con.mouse_x = x;
		con.mouse_y = y;

		if( match >= 0 )
		{
			con_floatmode = 7;
			con_floatlasty = match;
		}
		else if( CS_In( &cst.close, x, y )) con_floatmode = 4;
		else if( CS_In( &cst.submit, x, y )) con_floatmode = 5;
		else if( Con_SteamScrollClick( x, y )) con_floatmode = 0;
		else if( Con_SteamDragStart( x, y )) con_floatmode = cs_drag;
		else if( CS_In( &cst.hist, x, y )) con_floatmode = 3;
		else con_floatmode = 6;

		return true;
	}

	if( finger != con_floatfinger )
		return false;

	con.mouse_x = x;
	con.mouse_y = y;

	if( type == 2 ) // motion
	{
		if( cs_drag )
			Con_SteamDragMove( x, y );
		else if( con_floatmode == 3 || con_floatmode == 6 )
		{
			int row = Q_max( 1, con.curFont->charHeight );

			if( con_floatmode == 6 && abs( y - con_floatlasty ) > row )
				con_floatmode = 3;

			// the text follows the finger
			while( con_floatmode == 3 && y - con_floatlasty >= row )
			{
				Con_PageUp( 1 );
				con_floatlasty += row;
			}
			while( con_floatmode == 3 && con_floatlasty - y >= row )
			{
				Con_PageDown( 1 );
				con_floatlasty -= row;
			}
		}
		return true;
	}

	// up
	if( type == 1 )
	{
		if( con_floatmode == 4 && CS_In( &cst.close, x, y ))
		{
			Con_FloatClose( );
			return true;
		}

		if( con_floatmode == 5 && CS_In( &cst.submit, x, y ))
		{
			Key_Console( K_ENTER );
			Con_FloatFocus( );
		}
		else if( con_floatmode == 6 || ( con_floatmode == 3 && abs( y - con_floatlasty ) < con.curFont->charHeight ))
		{
			// plain tap on the window: type into it
			if( con_floatmode == 6 || CS_In( &cst.hist, x, y ))
				Con_FloatFocus( );
		}
		else if( con_floatmode == 7 )
		{
			Con_UseMatch( con_floatlasty, " " );
			con_match.sel = -1;
			con_match.shown = 0;
			Con_InputCompletion( );
		}

		cs_drag = 0;
		con_floatmode = 0;
		con_floatfinger = -1;
		return true;
	}

	return true;
}

// keys that edit the line (the soft keyboard sends these as key events)
qboolean Con_FloatKey( int key )
{
	if( !Con_FloatShown( ) || !con_floatfocus )
		return false;

	switch( key )
	{
	case K_ENTER: case K_KP_ENTER: case K_BACKSPACE: case K_DEL: case K_TAB:
	case K_LEFTARROW: case K_RIGHTARROW: case K_UPARROW: case K_DOWNARROW:
	case K_HOME: case K_END: case K_PGUP: case K_PGDN:
		Key_Console( key );
		return true;
	}

	return false;
}

// typed characters
void Con_FloatChar( int key )
{
	if( !Con_FloatShown( ) || !con_floatfocus )
		return;

	if( key == '\\n' )
	{
		if( !COM_StringEmpty( con.input.buffer ))
			Key_Console( K_ENTER );
		return;
	}

	if( key == '`' || key == '~' )
		return;

	Field_CharEvent( &con.input, key );
	Con_InputCompletion( );
}

/*
================
Con_MouseMove

================
*/
void Con_MouseMove( int x, int y )""")
    save("console.c", s)

# prototypes
h = load("client.h")
if "Con_FloatTouch" not in h:
    h = rep(h, "void Con_CharEvent( int key );\n",
            "void Con_CharEvent( int key );\nqboolean Con_FloatActive( void );\nqboolean Con_FloatTouch( int type, int finger, int x, int y );\nqboolean Con_FloatKey( int key );\nvoid Con_FloatChar( int key );\n")
    save("client.h", h)

# touch: the window gets touches that start on it, the game gets the rest
t = load("input/in_touch.c")
if "Con_FloatTouch" not in t:
    t = rep(t, "\t// simulate menu mouse click\n\tif( cls.key_dest != key_game && !touch_in_menu.value )",
            "\t// CS-Droid: floating console window\n\tif( touch.state == state_none && cls.key_dest == key_game && Con_FloatTouch( (int)type, fingerID, (int)( x * refState.width ), (int)( y * refState.height )))\n\t\treturn true;\n\n\t// simulate menu mouse click\n\tif( cls.key_dest != key_game && !touch_in_menu.value )")
    save("input/in_touch.c", t)

# keys and characters
k = load("input/in_keys.c")
if "Con_FloatKey" not in k:
    k = rep(k, "\t// distribute the key down event to the apropriate handler\n\tif( cls.key_dest == key_game )\n\t{\n\t\tKey_AddKeyCommands( key, kb, down );\n\t}",
            "\t// CS-Droid: floating console window takes the line editing keys while typing\n\tif( cls.key_dest == key_game && Con_FloatKey( key ))\n\t\treturn;\n\n\t// distribute the key down event to the apropriate handler\n\tif( cls.key_dest == key_game )\n\t{\n\t\tKey_AddKeyCommands( key, kb, down );\n\t}")
    k = rep(k, "\telse if( cls.key_dest == key_menu )\n\t{\n\t\tUI_CharEvent( key );\n\t}\n}",
            "\telse if( cls.key_dest == key_menu )\n\t{\n\t\tUI_CharEvent( key );\n\t}\n\telse if( cls.key_dest == key_game )\n\t{\n\t\tCon_FloatChar( key ); // CS-Droid: floating console window\n\t}\n}")
    save("input/in_keys.c", k)
print("console float ok")
