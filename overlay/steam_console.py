# Steam-style console: a grey-green "Console" window with a title bar, a sunken
# output pane, an input box and a Submit button. Engine side (console.c).
# `con_steam 0` brings back the old full-width console.
p = "xash3d-fwgs/engine/client/console.c"
s = open(p).read()


def once(a, b):
    global s
    assert s.count(a) == 1, a[:70]
    s = s.replace(a, b, 1)


if "con_steam" not in s:
    once('static CVAR_DEFINE_AUTO( con_showcompletion,',
         'static CVAR_DEFINE_AUTO( con_steam, "1", FCVAR_ARCHIVE, "draw the console as a Steam-style window" );\n'
         'static CVAR_DEFINE_AUTO( con_clipboard, "0", FCVAR_ARCHIVE, "show clipboard buttons in the console title bar" );\n'
         'static CVAR_DEFINE_AUTO( con_showcompletion,')
    once('Cvar_RegisterVariable( &con_showcompletion );',
         'Cvar_RegisterVariable( &con_showcompletion );\n\tCvar_RegisterVariable( &con_steam );\n\tCvar_RegisterVariable( &con_clipboard );')

    once('\tCON_BUTTON_PASTE,\n', '\tCON_BUTTON_PASTE,\n\tCON_BUTTON_SUBMIT,\n\tCON_BUTTON_CLOSE,\n')
    once('\t"Paste",\n', '\t"Paste",\n\t"Submit",\n\t"X",\n')

    # ---- window geometry, content area and frame
    once('''/*
================
Con_LayoutButtons
''', '''static void Con_LayoutButtons( const wrect_t *safe );

static qboolean Con_Steam( void )
{
	return con_steam.value && con.curFont && cls.key_dest == key_console;
}

static void Con_GetWindowRect( int lines, wrect_t *rc )
{
	Con_GetSafeArea( lines, rc );

	int side = ( rc->right - rc->left ) / 16;
	int edge = con.curFont->charHeight / 2;

	rc->left += side;
	rc->right -= side;
	rc->top += edge;
	rc->bottom -= edge;
}

// area the text, input line and buttons are laid out in
static void Con_GetContentArea( int lines, wrect_t *rc )
{
	if( !con_steam.value || !con.curFont )
	{
		Con_GetSafeArea( lines, rc );
		return;
	}

	int ch = con.curFont->charHeight;

	Con_GetWindowRect( lines, rc );
	rc->left += ch / 2;
	rc->right -= ch / 2;
	rc->top += ch * 2;
}

static void Con_Bevel( int x, int y, int w, int h, qboolean sunken, int r, int g, int b )
{
	int t = Q_max( 1, refState.height / 540 );
	int lr = 136, lg = 145, lb = 128, dr = 40, dg = 46, db = 34;

	if( sunken )
	{
		lr = 40; lg = 46; lb = 34;
		dr = 136; dg = 145; db = 128;
	}

	ref.dllFuncs.FillRGBA( kRenderTransTexture, x, y, w, h, r, g, b, 255 );
	ref.dllFuncs.FillRGBA( kRenderTransTexture, x, y, w, t, lr, lg, lb, 255 );
	ref.dllFuncs.FillRGBA( kRenderTransTexture, x, y, t, h, lr, lg, lb, 255 );
	ref.dllFuncs.FillRGBA( kRenderTransTexture, x, y + h - t, w, t, dr, dg, db, 255 );
	ref.dllFuncs.FillRGBA( kRenderTransTexture, x + w - t, y, t, h, dr, dg, db, 255 );
}

static void Con_DrawWindow( int lines )
{
	wrect_t win, area;
	int ch = con.curFont->charHeight;

	Con_GetWindowRect( lines, &win );
	Con_GetContentArea( lines, &area );

	// dim the game; with no game behind, clear to black
	if( cls.state == ca_active && !Con_BackgroundMapActive( ))
		ref.dllFuncs.FillRGBA( kRenderTransTexture, 0, 0, refState.width, refState.height, 0, 0, 0, 96 );
	else ref.dllFuncs.FillRGBA( kRenderTransTexture, 0, 0, refState.width, refState.height, 0, 0, 0, 255 );

	Con_Bevel( win.left, win.top, win.right - win.left, win.bottom - win.top, false, 76, 88, 68 );
	CL_DrawString( area.left, win.top + ch / 2, "Console", g_color_table[7], con.curFont, 0 );

	// output pane and input box
	Con_Bevel( area.left, area.top, area.right - area.left, area.bottom - area.top - ch * 5 / 2, true, 62, 70, 55 );
	Con_LayoutButtons( &area );
	Con_Bevel( area.left, area.bottom - ch * 9 / 4,
		con.buttons[CON_BUTTON_SUBMIT].left - area.left - ch / 2, ch * 3 / 2, true, 62, 70, 55 );
}

/*
================
Con_LayoutButtons
''')

    a = s.index('	// right aligned on the input line\n')
    b = s.index('/*\n================\nCon_CheckResize', a)
    s = s[:a] + '''	if( !con_steam.value )
	{
		// right aligned on the input line
		for( int i = CON_BUTTON_PASTE; i >= 0; i-- )
		{
			wrect_t *rc = &con.buttons[i];
			int width;

			CL_DrawStringLen( con.curFont, con_buttons[i], &width, NULL, 0 );

			rc->left = right - width - pad * 2;
			rc->right = right;
			rc->top = top;
			rc->bottom = top + con.curFont->charHeight;
			right = rc->left - pad;
		}

		memset( &con.buttons[CON_BUTTON_SUBMIT], 0, sizeof( wrect_t ) * 2 );
		return;
	}

	// Submit beside the input box; close and clipboard buttons in the title bar
	int ch = con.curFont->charHeight;
	int title = safe->top - ch * 3 / 2;
	const int order[] = { CON_BUTTON_CLOSE, CON_BUTTON_PASTE, CON_BUTTON_COPY, CON_BUTTON_SELECT_ALL };

	right = safe->right;

	// CS 1.6 only has the X; con_clipboard 1 brings the clipboard buttons back
	int shown = con_clipboard.value ? 4 : 1;
	memset( con.buttons, 0, sizeof( con.buttons ));

	for( int i = 0; i < shown; i++ )
	{
		wrect_t *rc = &con.buttons[order[i]];
		int width;

		CL_DrawStringLen( con.curFont, con_buttons[order[i]], &width, NULL, 0 );

		rc->left = right - width - pad * 2;
		rc->right = right;
		rc->top = title;
		rc->bottom = title + ch;
		right = rc->left - pad * 2;
	}

	int width;
	wrect_t *submit = &con.buttons[CON_BUTTON_SUBMIT];

	CL_DrawStringLen( con.curFont, con_buttons[CON_BUTTON_SUBMIT], &width, NULL, 0 );
	submit->left = safe->right - width - pad * 4;
	submit->right = safe->right;
	submit->top = safe->bottom - ch * 9 / 4;
	submit->bottom = submit->top + ch * 3 / 2;
}

''' + s[b:]

    once('''	Con_GetSafeArea( refState.height, &safe );

	int width = (( safe.right''', '''	Con_GetContentArea( refState.height, &safe );

	int width = (( safe.right''')
    once('buttons = ( safe.right - con.buttons[0].left ) / charWidth;',
         'buttons = ( safe.right - con.buttons[con_steam.value ? CON_BUTTON_SUBMIT : 0].left ) / charWidth;')

    once('''		Con_GetSafeArea( lines, &safe );

		*x = safe.left''', '''		Con_GetContentArea( lines, &safe );

		*x = safe.left''')

    # ---- drawing
    once('''	// draw the background
	ref.dllFuncs.GL_SetRenderMode( kRenderNormal );''', '''	qboolean steam = Con_Steam();
	rgba_t oldcolor;

	// draw the background
	ref.dllFuncs.GL_SetRenderMode( kRenderNormal );''')
    a = s.index('	if( refState.width * 3 / 4 < refState.height && lines >= refState.height )')
    b = s.index('	if( !con.curFont || !host.allow_console )', a)
    s = s[:a] + '	if( !steam )\n	{\n' + ''.join('\t' + l + '\n' for l in s[a:b].rstrip().split('\n')) + '	}\n\n' + s[b:]

    once('''	Con_GetSafeArea( lines, &safe );

	// draw current version''', '''	if( steam )
	{
		// Steam off-white instead of the orange default, for this window only
		const rgba_t white = { 216, 222, 211, 255 };

		memcpy( oldcolor, g_color_table[7], sizeof( oldcolor ));
		memcpy( g_color_table[7], white, sizeof( white ));
		Con_DrawWindow( lines );
		Con_GetContentArea( lines, &safe );
	}
	else Con_GetSafeArea( lines, &safe );

	// draw current version''')

    a = s.index('#if XASH_MOBILE_PLATFORM\n\t// the top of the screen might be hidden')
    b = s.index('#endif', a) + len('#endif\n')
    s = s[:a] + '	if( !steam )\n	{\n' + s[a:b] + '	}\n' + s[b:]

    once('safe.bottom - (con.curFont->charHeight * 2.0f);',
         'safe.bottom - (con.curFont->charHeight * ( steam ? 3.0f : 2.0f ));')
    once('''	SCR_DrawFPS( Q_max( y, 4 )); // to avoid to hide fps counter
''', '''	SCR_DrawFPS( Q_max( y, 4 )); // to avoid to hide fps counter

	if( steam )
		memcpy( g_color_table[7], oldcolor, sizeof( oldcolor ));
''')

    once('''		ref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, rc->right - rc->left, rc->bottom - rc->top, 0, 0, 0, 160 );
		CL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top,''', '''		if( rc->right <= rc->left )
			continue;

		if( con_steam.value )
			Con_Bevel( rc->left, rc->top, rc->right - rc->left, rc->bottom - rc->top, false, 76, 88, 68 );
		else ref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, rc->right - rc->left, rc->bottom - rc->top, 0, 0, 0, 160 );
		CL_DrawString( rc->left + con.curFont->charWidths[' '] * ( i == CON_BUTTON_SUBMIT ? 2 : 1 ),
			rc->top + ( rc->bottom - rc->top - con.curFont->charHeight ) / 2,''')

    # ---- clicks
    once('''		Field_Paste( &con.input );
		Con_InputCompletion();
		return;
''', '''		Field_Paste( &con.input );
		Con_InputCompletion();
		return;
	case CON_BUTTON_SUBMIT:
		Key_Console( K_ENTER );
		return;
	case CON_BUTTON_CLOSE:
		Key_Console( K_ESCAPE );
		return;
''')

    # ---- dragging by the title bar, and the list of matching commands
    once('static void Con_GetWindowRect( int lines, wrect_t *rc )\n{', '''#define CON_MATCHES 6

static struct
{
	int x, y;		// window offset from its home position
	int last_x, last_y;
	qboolean dragging;
} con_win;

static struct
{
	char name[CON_MATCHES][64];
	char value[CON_MATCHES][64];
	wrect_t rc[CON_MATCHES];
	const char *prefix;
	int count, shown;
} con_match;

static void Con_Bevel( int x, int y, int w, int h, qboolean sunken, int r, int g, int b );

static void Con_GetWindowRect( int lines, wrect_t *rc )
{''')

    once('''	int side = ( rc->right - rc->left ) / 16;
	int edge = con.curFont->charHeight / 2;

	rc->left += side;
	rc->right -= side;
	rc->top += edge;
	rc->bottom -= edge;
}''', '''	int side = ( rc->right - rc->left ) / 8;
	int edge = con.curFont->charHeight / 2;

	rc->left += side;
	rc->right -= side;
	rc->top += edge;
	rc->bottom -= Q_max( edge, ( rc->bottom - rc->top ) / 10 );

	// move by the dragged offset, keeping the whole window on screen
	wrect_t screen;
	Con_GetSafeArea( refState.height, &screen );

	con_win.x = bound( screen.left - rc->left, con_win.x, screen.right - rc->right );
	con_win.y = bound( screen.top - rc->top, con_win.y, Q_max( 0, screen.bottom - rc->bottom ));

	rc->left += con_win.x;
	rc->right += con_win.x;
	rc->top += con_win.y;
	rc->bottom += con_win.y;
}

qboolean Con_IsDragging( void )
{
	return con_win.dragging;
}

void Con_EndDrag( void )
{
	con_win.dragging = false;
}

static void Con_AddMatch( const char *name, const char *value )
{
	if( Q_strnicmp( name, con_match.prefix, Q_strlen( con_match.prefix )))
		return;

	// keep the first few in alphabetical order
	int i = con_match.count;

	while( i > 0 && Q_stricmp( name, con_match.name[i - 1] ) < 0 )
		i--;

	if( i >= CON_MATCHES )
		return;

	for( int j = Q_min( con_match.count, CON_MATCHES - 1 ); j > i; j-- )
	{
		memcpy( con_match.name[j], con_match.name[j - 1], sizeof( con_match.name[0] ));
		memcpy( con_match.value[j], con_match.value[j - 1], sizeof( con_match.value[0] ));
	}

	Q_strncpy( con_match.name[i], name, sizeof( con_match.name[0] ));
	Q_strncpy( con_match.value[i], value, sizeof( con_match.value[0] ));

	if( con_match.count < CON_MATCHES )
		con_match.count++;
}

static void Con_MatchCommand( const char *name, const void *unused, const void *desc, void *ptr )
{
	Con_AddMatch( name, "" );
}

static void Con_MatchCvar( const char *name, const void *value, const void *desc, void *ptr )
{
	Con_AddMatch( name, value );
}

// popup above the input box, so the on-screen keyboard doesn't cover it
static void Con_DrawMatches( const wrect_t *area )
{
	const char *text = con.input.buffer;
	int ch = con.curFont->charHeight;
	int row = ch * 3 / 2;

	con_match.shown = 0;
	con_match.count = 0;

	if( *text == '\\\\' || *text == '/' )
		text++;

	if( !*text || Q_strchr( text, ' ' ))
		return;

	con_match.prefix = text;
	Cmd_LookupCmds( NULL, NULL, (setpair_t)Con_MatchCommand );
	Cvar_LookupVars( 0, NULL, NULL, (setpair_t)Con_MatchCvar );

	int bottom = area->bottom - ch * 5 / 2;
	int rows = Q_min( con_match.count, ( bottom - area->top ) / row );

	if( rows <= 0 )
		return;

	int width = ( area->right - area->left ) * 2 / 3;

	Con_Bevel( area->left, bottom - rows * row, width, rows * row, false, 76, 88, 68 );

	for( int i = 0; i < rows; i++ )
	{
		wrect_t *rc = &con_match.rc[i];
		char line[140];

		rc->left = area->left;
		rc->right = area->left + width;
		rc->top = bottom - ( rows - i ) * row;
		rc->bottom = rc->top + row;

		Q_snprintf( line, sizeof( line ), "%s %s", con_match.name[i], con_match.value[i] );
		CL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top + ( row - ch ) / 2, line, g_color_table[7], con.curFont, 0 );
	}

	con_match.shown = rows;
}

static int Con_MatchAt( int x, int y )
{
	if( !con_steam.value )
		return -1;

	for( int i = 0; i < con_match.shown; i++ )
	{
		const wrect_t *rc = &con_match.rc[i];

		if( x >= rc->left && x < rc->right && y >= rc->top && y < rc->bottom )
			return i;
	}

	return -1;
}''')

    once('''	Con_DrawButtons( &safe );
''', '''	Con_DrawButtons( &safe );
	if( steam )
		Con_DrawMatches( &safe );
	else con_match.shown = 0;
''')

    once('return cls.key_dest == key_console && Con_ButtonAt( x, y ) >= 0;',
         'return cls.key_dest == key_console && ( Con_ButtonAt( x, y ) >= 0 || Con_MatchAt( x, y ) >= 0 );')

    once('''	con.mouse_y = y;

	if( !con.sel.dragging )''', '''	con.mouse_y = y;

	if( con_win.dragging )
	{
		if( Key_IsDown( K_MOUSE1 ))
		{
			con_win.x += x - con_win.last_x;
			con_win.y += y - con_win.last_y;
			con_win.last_x = x;
			con_win.last_y = y;
		}
		else con_win.dragging = false;
		return;
	}

	if( !con.sel.dragging )''')

    once('''	switch( Con_ButtonAt( con.mouse_x, con.mouse_y ))''', '''	int match = Con_MatchAt( con.mouse_x, con.mouse_y );

	if( match >= 0 )
	{
		Con_ClearField( &con.input );
		Q_snprintf( con.input.buffer, sizeof( con.input.buffer ), "%s ", con_match.name[match] );
		con.input.cursor = Q_strlen( con.input.buffer );
		con.input.scroll = Q_max( 0, con.input.cursor - con.input.widthInChars + 1 );
		con_match.shown = 0;
		Con_InputCompletion();
		return;
	}

	switch( Con_ButtonAt( con.mouse_x, con.mouse_y ))''')

    once('''	Con_ClearSelection();

	if( Con_TextAt(''', '''	Con_ClearSelection();

	if( Con_Steam( ))
	{
		wrect_t win;
		Con_GetWindowRect( Con_DestHeight(), &win );

		if( con.mouse_x >= win.left && con.mouse_x < win.right
			&& con.mouse_y >= win.top && con.mouse_y < win.top + con.curFont->charHeight * 2 )
		{
			con_win.dragging = true;
			con_win.last_x = con.mouse_x;
			con_win.last_y = con.mouse_y;
			return;
		}
	}

	if( Con_TextAt(''')
    once('static void Con_MouseClick( void )\n{', 'static int Con_DestHeight( void );\n\nstatic void Con_MouseClick( void )\n{')
    open(p, "w").write(s)

    # ---- touch: a finger on the title bar moves the window instead of scrolling
    q = "xash3d-fwgs/engine/client/input/in_touch.c"
    t = open(q).read()
    a = "\t\t\tstatic float x1 = 0.0f;\n\t\t\tx1 += dx;\n"
    b = "\t\t\t// exit of console area\n"
    assert t.count(a) == 1 and t.count(b) == 1
    i = t.index(a)
    j = t.index(b)
    body = t[i:j].rstrip().split("\n")
    body = [l for l in body if "static float x1" not in l]
    t = t[:i] + '''			static float x1 = 0.0f; // also read by swipe-to-exit below
			qboolean moving = cls.key_dest == key_console && Con_IsDragging();

			if( moving )
			{
				x1 = 0.0f; // dragging sideways must not count as swipe-to-exit
				if( type != event_down )
					Con_MouseMove( x * refState.width, y * refState.height );
				if( type == event_up )
					Con_EndDrag();
			}
			else
			{
''' + "\n".join("\t" + l if l else l for l in body) + "\n\t\t\t}\n\n" + t[j:]
    open(q, "w").write(t)

    h = "xash3d-fwgs/engine/client/client.h"
    t = open(h).read()
    a = "void Key_Console( int key );"
    assert t.count(a) == 1
    open(h, "w").write(t.replace(a, a + "\nqboolean Con_IsDragging( void );\nvoid Con_EndDrag( void );"))
