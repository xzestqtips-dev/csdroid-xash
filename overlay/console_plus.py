# CS-Droid console + startup configs, all in one patch:
#  - cvar chaining, see-through background, autocomplete popup (console.c)
#  - no valve.rc: load config.cfg, userconfig.cfg and autoexec.cfg (host.c)
# Console: cvar chaining, see-through background, CS 1.6-style autocomplete popup (stock console).
p = "xash3d-fwgs/engine/client/console.c"
s = open(p).read()

def rep(a, b):
    global s
    assert s.count(a) == 1, a
    s = s.replace(a, b, 1)

func = r'''// CS-Droid: run "a 1 b 1" as two commands. Returns false if the line isn't a cvar chain
static qboolean Con_RunCvarChain( const char *line )
{
	char buf[1024], out[1200];
	char *tok[64];
	char *c;
	int n = 0, i;
	size_t len = 0;

	if( Q_strchr( line, ';' ) || Q_strlen( line ) >= sizeof( buf ))
		return false;

	Q_strncpy( buf, line, sizeof( buf ));

	// split on spaces, keeping "quoted values" whole (quotes included)
	for( c = buf; *c; )
	{
		qboolean quoted = false;

		while( *c && (byte)*c <= ' ' )
			c++;
		if( !*c )
			break;
		if( n == 64 )
			return false;
		tok[n++] = c;

		for( ; *c && ( quoted || (byte)*c > ' ' ); c++ )
		{
			if( *c == '"' )
				quoted = !quoted;
		}
		if( *c )
			*c++ = 0;
	}

	if( n < 4 || ( n & 1 ))
		return false;

	for( i = 0; i < n; i += 2 )
	{
		if( !Cvar_FindVar( tok[i] ))
			return false;
	}

	out[0] = 0;
	for( i = 0; i < n; i += 2 )
		len += Q_snprintf( out + len, sizeof( out ) - len, "%s %s\n", tok[i], tok[i+1] );

	Cbuf_AddText( out );
	return true;
}

'''

if "Con_RunCvarChain" not in s:
    a = "/*\n====================\nKey_Console\n"
    if s.count(a) != 1:
        a = "void Key_Console( int key )\n{"
    rep(a, func + a)
    rep("""		if( con.input.buffer[0] == '\\\\' || ( con.input.buffer[0] == '/' && con.input.buffer[1] != '/' ))
			Cbuf_AddText( con.input.buffer + 1 ); // skip backslash
		else Cbuf_AddText( con.input.buffer ); // valid command
		Cbuf_AddText( "\\n" );
""", """		const char *line = con.input.buffer;

		if( line[0] == '\\\\' || ( line[0] == '/' && line[1] != '/' ))
			line++; // skip backslash

		if( !Con_RunCvarChain( line ))
		{
			Cbuf_AddText( line );
			Cbuf_AddText( "\\n" );
		}
""")
    open(p, "w").write(s)

# ---- see-through console + CS 1.6-style autocomplete popup (stock console) ----
s = open(p).read()
if "con_alpha" not in s:
    rep('static CVAR_DEFINE_AUTO( con_showcompletion,',
        'static CVAR_DEFINE_AUTO( con_alpha, "0.5", FCVAR_ARCHIVE, "console background opacity, 0.15 - 1" );\n'
        'static CVAR_DEFINE_AUTO( con_showcompletion,')
    rep('Cvar_RegisterVariable( &con_showcompletion );',
        'Cvar_RegisterVariable( &con_showcompletion );\n\tCvar_RegisterVariable( &con_alpha );')

    # background: let the game show through (a little darkening keeps the text readable)
    rep(r"""	ref.dllFuncs.GL_SetRenderMode( kRenderNormal );
	ref.dllFuncs.Color4ub( 255, 255, 255, 255 ); // to prevent grab color from screenfade
""", r"""	byte bgalpha = (byte)( bound( 0.15f, con_alpha.value, 1.0f ) * 255 );

	ref.dllFuncs.GL_SetRenderMode( bgalpha < 255 ? kRenderTransTexture : kRenderNormal );
	ref.dllFuncs.Color4ub( 255, 255, 255, bgalpha ); // to prevent grab color from screenfade
""")
    rep(r"""refState.width, refState.width * 3 / 4, 0, 0, 1, 1, con.background );
""", r"""refState.width, refState.width * 3 / 4, 0, 0, 1, 1, con.background );

	if( bgalpha < 255 )
	{
		ref.dllFuncs.FillRGBA( kRenderTransTexture, 0, 0, refState.width, lines, 0, 0, 0, 90 );
		ref.dllFuncs.GL_SetRenderMode( kRenderNormal );
		ref.dllFuncs.Color4ub( 255, 255, 255, 255 );
	}
""")

    block = r'''// ---- CS-Droid: autocomplete popup (CS 1.6 style) ----
#define CON_MATCHES 10

static struct
{
	char name[CON_MATCHES][64];
	char value[CON_MATCHES][64];
	wrect_t rc[CON_MATCHES];
	const char *prefix;
	int count, shown, total;
	int sel;		// highlighted row, -1 = none
	int head;		// length of the finished "cvar value " pairs before the word
	char filled[256];	// input text we put there ourselves
} con_match = { .sel = -1 };

// split on spaces, keeping "quoted values" whole
static int Con_SplitLine( char *c, char **tok, int max )
{
	int n = 0;

	while( *c )
	{
		qboolean quoted = false;

		while( *c && (byte)*c <= ' ' )
			c++;
		if( !*c )
			break;
		if( n == max )
			return -1;
		tok[n++] = c;

		for( ; *c && ( quoted || (byte)*c > ' ' ); c++ )
		{
			if( *c == '"' )
				quoted = !quoted;
		}
		if( *c )
			*c++ = 0;
	}

	return n;
}

// put match i in place of the word being typed
static void Con_UseMatch( int i, const char *tail )
{
	char text[256];

	Q_snprintf( text, sizeof( text ), "%.*s%s%s", con_match.head, con.input.buffer, con_match.name[i], tail );
	Con_ClearField( &con.input );
	Q_strncpy( con.input.buffer, text, sizeof( con.input.buffer ));
	con.input.cursor = Q_strlen( con.input.buffer );
	con.input.scroll = Q_max( 0, con.input.cursor - con.input.widthInChars + 1 );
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

// popup above the input line, so the on-screen keyboard does not cover it
static void Con_DrawMatches( const wrect_t *safe )
{
	const char *text = con.input.buffer;
	int ch = con.curFont->charHeight;
	int row = ch * 5 / 4;

	con_match.shown = 0;

	if( cls.key_dest != key_console )
		return;

	// while cycling with Tab, keep the list that was typed for
	if( con_match.sel < 0 || Q_strcmp( text, con_match.filled ))
	{
		const char *word = Q_strrchr( text, ' ' );

		con_match.sel = -1;
		con_match.count = con_match.total = 0;
		word = word ? word + 1 : text;
		if( word == text && ( *word == '\\' || *word == '/' ))
			word++;

		if( !*word )
			return;

		con_match.head = word - text;

		if( Q_strchr( text, ' ' ))
		{
			char head[256], *tok[64];
			const char *start = text;
			int n, i;

			if( *start == '\\' || *start == '/' )
				start++;

			Q_strncpy( head, start, Q_min( (int)sizeof( head ), (int)( word - start ) + 1 ));
			n = Con_SplitLine( head, tok, 64 );

			if( n < 2 || ( n & 1 ))
				return;

			for( i = 0; i < n; i += 2 )
			{
				if( !Cvar_FindVar( tok[i] ))
					return;
			}
		}

		con_match.prefix = word;
		Cmd_LookupCmds( NULL, NULL, (setpair_t)Con_MatchCommand );
		Cvar_LookupVars( 0, NULL, NULL, (setpair_t)Con_MatchCvar );
	}

	con_match.total = con_match.count;

	int bottom = safe->bottom - ch * 2 - ch / 4;
	int rows = Q_min( con_match.count, ( bottom - safe->top ) / row );

	if( rows <= 0 )
		return;

	int width = ( safe->right - safe->left ) * 2 / 3;
	int left = safe->left + con.curFont->charWidths[' '];

	ref.dllFuncs.FillRGBA( kRenderTransTexture, left - 2, bottom - rows * row - 2, width + 4, rows * row + 4, 120, 130, 110, 255 );
	ref.dllFuncs.FillRGBA( kRenderTransTexture, left, bottom - rows * row, width, rows * row, 12, 14, 10, 245 );

	for( int i = 0; i < rows; i++ )
	{
		wrect_t *rc = &con_match.rc[i];
		char line[140];

		rc->left = left;
		rc->right = left + width;
		rc->top = bottom - ( rows - i ) * row;
		rc->bottom = rc->top + row;

		if( i == con_match.sel )
			ref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, width, row, 150, 136, 48, 255 );

		Q_snprintf( line, sizeof( line ), "%s %s", con_match.name[i], con_match.value[i] );
		CL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top + ( row - ch ) / 2, line, g_color_table[7], con.curFont, 0 );
	}

	con_match.shown = rows;
}

static int Con_MatchAt( int x, int y )
{
	for( int i = 0; i < con_match.shown; i++ )
	{
		const wrect_t *rc = &con_match.rc[i];

		if( x >= rc->left && x < rc->right && y >= rc->top && y < rc->bottom )
			return i;
	}

	return -1;
}

'''
    rep("/*\n================\nCon_ButtonAt\n", block + "/*\n================\nCon_ButtonAt\n")
    rep("return cls.key_dest == key_console && Con_ButtonAt( x, y ) >= 0;",
        "return cls.key_dest == key_console && ( Con_ButtonAt( x, y ) >= 0 || Con_MatchAt( x, y ) >= 0 );")
    rep(r"""static void Con_MouseClick( void )
{
	switch( Con_ButtonAt( con.mouse_x, con.mouse_y ))""", r"""static void Con_MouseClick( void )
{
	int match = Con_MatchAt( con.mouse_x, con.mouse_y );

	if( match >= 0 )
	{
		Con_UseMatch( match, " " );
		con_match.sel = -1;
		con_match.shown = 0;
		Con_InputCompletion();
		return;
	}

	switch( Con_ButtonAt( con.mouse_x, con.mouse_y ))""")
    rep("	Con_DrawInput( &safe );\n	Con_DrawButtons( &safe );",
        "	Con_DrawInput( &safe );\n	Con_DrawMatches( &safe );\n	Con_DrawButtons( &safe );")

    # Tab / Shift+Tab cycle; arrows move once you are in the list
    rep("	// command completion\n	if( key == K_TAB", r"""	// CS 1.6-style cycling through the suggestion list
	if( con_match.shown > 0 && ( key == K_TAB
		|| ( con_match.sel >= 0 && !Q_strcmp( con.input.buffer, con_match.filled ) && ( key == K_UPARROW || key == K_DOWNARROW ))))
	{
		int step = ( key == K_UPARROW || ( key == K_TAB && Key_IsDown( K_SHIFT ))) ? -1 : 1;
		int next;

		if( con_match.sel >= 0 && Q_strcmp( con.input.buffer, con_match.filled ))
			con_match.sel = -1;

		if( con_match.sel < 0 )
			next = step > 0 ? 0 : con_match.shown - 1;
		else next = ( con_match.sel + step + con_match.shown ) % con_match.shown;

		Con_UseMatch( next, "" );
		con_match.sel = next;
		Q_strncpy( con_match.filled, con.input.buffer, sizeof( con_match.filled ));
		return;
	}

	// command completion
	if( key == K_TAB""")
    open(p, "w").write(s)
print("console plus ok")


# ---- startup: without a valve.rc, load config.cfg, then userconfig.cfg and autoexec.cfg ----
h = "xash3d-fwgs/engine/common/host.c"
t = open(h).read()
if "CS-Droid: startup configs" not in t:
    a = '\t\t\tCbuf_AddText( "exec config.cfg\\n" );\n\t\t\tCbuf_Execute();\n'
    assert t.count(a) == 1
    t = t.replace(a, a + """\t\t\t// CS-Droid: startup configs, the way CS 1.6's valve.rc does
\t\t\tif( FS_FileExists( "userconfig.cfg", false ))
\t\t\t{
\t\t\t\tCbuf_AddText( "exec userconfig.cfg\\n" );
\t\t\t\tCbuf_Execute();
\t\t\t}

\t\t\tif( FS_FileExists( "autoexec.cfg", false ))
\t\t\t{
\t\t\t\tCbuf_AddText( "exec autoexec.cfg\\n" );
\t\t\t\tCbuf_Execute();
\t\t\t}
""", 1)
    open(h, "w").write(t)
print("startup configs ok")
