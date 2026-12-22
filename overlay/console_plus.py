# Console: cvar chaining, see-through window, CS 1.6-style autocomplete.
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

# ---- transparency and CS 1.6-style autocomplete ----
# Only for the Steam-styled console (steam_console.py). On the game's own console
# this part is skipped and only the cvar chaining above is applied.
s = open(p).read()
if "Con_Steam" not in s:
    print("console plus: stock console, skipping Steam-only transparency/autocomplete")
elif "con_alpha" not in s:
    rep('static CVAR_DEFINE_AUTO( con_clipboard,',
        'static CVAR_DEFINE_AUTO( con_alpha, "0.4", FCVAR_ARCHIVE, "console window opacity, 0.2 - 1" );\n'
        'static CVAR_DEFINE_AUTO( con_clipboard,')
    rep('Cvar_RegisterVariable( &con_clipboard );',
        'Cvar_RegisterVariable( &con_clipboard );\n\tCvar_RegisterVariable( &con_alpha );')

    # see-through panels (inner panels are lighter because they stack on the window)
    rep("ref.dllFuncs.FillRGBA( kRenderTransTexture, x, y, w, h, r, g, b, 255 );",
        "int a = (int)( bound( 0.2f, con_alpha.value, 1.0f ) * ( sunken ? 127 : 255 ));\n\n"
        "\tref.dllFuncs.FillRGBA( kRenderTransTexture, x, y, w, h, r, g, b, a );")
    rep("refState.width, refState.height, 0, 0, 0, 96 );", "refState.width, refState.height, 0, 0, 0, 32 );")

    rep("#define CON_MATCHES 6\n", "#define CON_MATCHES 10\n")
    rep("\tint count, shown;\n} con_match;\n", r"""	int count, shown;
	int sel;		// highlighted row, -1 = none
	int head;		// length of the finished "cvar value " pairs before the word
	char filled[256];	// input text we put there ourselves
} con_match;
""")

    # suggestions also for the next cvar in a chain
    rep(r"""	if( *text == '\\' || *text == '/' )
		text++;

	if( !*text || Q_strchr( text, ' ' ))
		return;

	con_match.prefix = text;
	Cmd_LookupCmds( NULL, NULL, (setpair_t)Con_MatchCommand );
	Cvar_LookupVars( 0, NULL, NULL, (setpair_t)Con_MatchCvar );
""", r"""	// while cycling with Tab, keep the list that was typed for
	if( con_match.sel < 0 || Q_strcmp( text, con_match.filled ))
	{
		const char *word = Q_strrchr( text, ' ' );

		con_match.sel = -1;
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
	else con_match.count = con_match.total;
""")
    rep("	con_match.count = 0;\n\n	// while", "\n	// while")
    rep("		con_match.sel = -1;\n		word =", "		con_match.sel = -1;\n		con_match.count = con_match.total = 0;\n		word =")
    rep("	else con_match.count = con_match.total;\n", "")
    rep("	int count, shown;\n	int sel;", "	int count, shown, total;\n	int sel;")
    rep("	int bottom = area->bottom - ch * 5 / 2;", "	con_match.total = con_match.count;\n\n	int bottom = area->bottom - ch * 5 / 2;")

    # solid popup with the selected row highlighted
    rep("	Con_Bevel( area->left, bottom - rows * row, width, rows * row, false, 76, 88, 68 );\n",
        "	ref.dllFuncs.FillRGBA( kRenderTransTexture, area->left, bottom - rows * row, width, rows * row, 76, 88, 68, 235 );\n")
    rep('		Q_snprintf( line, sizeof( line ), "%s %s",',
        '		if( i == con_match.sel )\n			ref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, width, row, 150, 136, 48, 255 );\n\n		Q_snprintf( line, sizeof( line ), "%s %s",')

    rep("static void Con_AddMatch( const char *name, const char *value )\n{", r"""// split on spaces, keeping "quoted values" whole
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
{""")

    # tap a suggestion
    a = s.index("		Con_ClearField( &con.input );\n		Q_snprintf( con.input.buffer, sizeof( con.input.buffer ), \"%s \", con_match.name[match] );")
    b = s.index("		con_match.shown = 0;\n", a)
    s = s[:a] + '		Con_UseMatch( match, " " );\n		con_match.sel = -1;\n' + s[b:]

    # Tab / Shift+Tab cycle; arrows move once you are in the list
    rep("	// command completion\n	if( key == K_TAB", r"""	// CS 1.6-style cycling through the suggestion list
	if( Con_Steam() && con_match.shown > 0 && ( key == K_TAB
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
