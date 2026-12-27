# CS-Droid: Steam GameUI-style console window (see overlay/console_steam.inc).
# Run after console_plus.py. Cvars: con_steam 1/0, con_steamalpha 0.2-1.
p = "xash3d-fwgs/engine/client/console.c"
s = open(p).read()

def rep(a, b):
    global s
    assert s.count(a) == 1, a
    s = s.replace(a, b, 1)

if "con_steamfont" not in s:
    inc = open("overlay/console_font.inc").read() + open("overlay/console_skin.inc").read() + open("overlay/console_steam.inc").read()

    # cvars
    rep('static CVAR_DEFINE_AUTO( con_alpha,',
        'static CVAR_DEFINE_AUTO( con_steam, "1", FCVAR_ARCHIVE, "Steam-style console window (0 = classic full-screen console)" );\n'
        'static CVAR_DEFINE_AUTO( con_steambuttons, "0", FCVAR_ARCHIVE, "show Select all / Copy / Paste in the Steam console title bar" );\n'
        'static CVAR_DEFINE_AUTO( con_steamalpha, "0.92", FCVAR_ARCHIVE, "Steam console window opacity, 0.2 - 1" );\n'
        'static CVAR_DEFINE_AUTO( con_alpha,')
    rep('Cvar_RegisterVariable( &con_alpha );',
        'Cvar_RegisterVariable( &con_alpha );\n\tCvar_RegisterVariable( &con_steam );\n\tCvar_RegisterVariable( &con_steamalpha );\n\tCvar_RegisterVariable( &con_steambuttons );')

    # the window code goes in before the button layout
    rep("/*\n================\nCon_LayoutButtons\n", inc + "/*\n================\nCon_LayoutButtons\n")

    # select/copy/paste live in the title bar
    rep("\tint right = safe->right - pad;\n\tint top = safe->bottom - con.curFont->charHeight * 2;\n",
        "\tint right = Con_SteamOn( ) ? cst.close.left - pad * 2 : safe->right - pad;\n"
        "\tint top = Con_SteamOn( ) ? cst.title.top + (( cst.title.bottom - cst.title.top ) - con.curFont->charHeight ) / 2\n"
        "\t\t: safe->bottom - con.curFont->charHeight * 2;\n")

    # line width and input width
    rep("\tif( con.curFont && con.curFont->hFontTexture )\n\t\tcharWidth = con.curFont->charWidths['O'] - 1;\n\n\twrect_t safe;\n\tCon_GetSafeArea( refState.height, &safe );",
        "\tif( con.curFont && con.curFont->hFontTexture )\n\t\tcharWidth = Con_SteamOn( ) ? con.curFont->charWidths['o'] : con.curFont->charWidths['O'] - 1;\n\n\twrect_t safe;\n\tCon_GetHistoryArea( refState.height, &safe );")
    rep("\tcon.input.widthInChars = width - buttons;",
        "\tcon.input.widthInChars = Con_SteamOn( ) ? Q_max( 8, ( cst.entry.right - cst.entry.left - CS_U( 8 )) / charWidth ) : width - buttons;")

    # fonts: the console atlas next to the stock ones
    rep("\t// sets the current font\n\tcon.curFont = &con.chars[fontSize];\n",
        """\t// sets the current font
	con_stdfont = fontSize;

	// Steam console font: stretched Tahoma, sized from the screen height
	con_steamu = Q_min( refState.height / 382.0f, refState.width / 640.0f );  // 4:3 screens: keep the window inside the width
	con_steamk = bound( 1, (int)( con_steamu + 0.5f ), 4 );
	Con_SteamLoadFont( Cvar_VariableString( "con_charset" ), &con_fontrender );

	Con_PickFont( );
""")
    rep("\tfor( int i = 0; i < ARRAYSIZE( con.chars ); i++ )\n\t\tCL_FreeFont( &con.chars[i] );\n\tcon.curFont = NULL;",
        "\tfor( int i = 0; i < ARRAYSIZE( con.chars ); i++ )\n\t\tCL_FreeFont( &con.chars[i] );\n\tCL_FreeFont( &con_steamfont );\n\tcon.curFont = NULL;")
    rep("\t// check for console width changes from a vid mode change\n\tCon_CheckResize ();",
        "\tif( con.curFont )\n\t\tCon_PickFont( );\n\n\t// check for console width changes from a vid mode change\n\tCon_CheckResize ();")

    # input line lives in the entry box
    rep("\tint y = safe->bottom - ( con.curFont->charHeight * 2 );\n\tCL_DrawCharacter( safe->left + con.curFont->charWidths[' '], y, ']', g_color_table[7], con.curFont, 0 );\n\tint x = Field_DrawInputLine( safe->left + con.curFont->charWidths[' ']*2, y, &con.input, 255, true );",
        """\tint y = safe->bottom - ( con.curFont->charHeight * 2 );
	int tx = safe->left + con.curFont->charWidths[' ']*2;

	if( Con_SteamOn( ))
	{
		tx = cst.entry.left + CS_U( 2 );
		y = cst.entry.top + CS_U( 2 );
	}
	else CL_DrawCharacter( safe->left + con.curFont->charWidths[' '], y, ']', g_color_table[7], con.curFont, 0 );

	int x = Field_DrawInputLine( tx, y, &con.input, 255, true );""")
    rep("Field_DrawInputLine( safe->left + con.curFont->charWidths[' ']*2 + x, y, &con.input_completion, 128, false );",
        "Field_DrawInputLine( tx + x, y, &con.input_completion, 128, false );")

    # popup: under the window (above the entry box when there is no room), as wide as its text, flat
    rep("\tint bottom = safe->bottom - ch * 2 - ch / 4;\n\tint rows = Q_min( con_match.count, ( bottom - safe->top ) / row );\n\n\tif( rows <= 0 )\n\t\treturn;\n\n\tint width = ( safe->right - safe->left ) * 2 / 3;\n\tint left = safe->left + con.curFont->charWidths[' '];",
        "\tint bottom = safe->bottom - ch * 2 - ch / 4;\n\tint rows = Q_min( con_match.count, ( bottom - safe->top ) / row );\n\tint width = ( safe->right - safe->left ) * 2 / 3;\n\tint left = safe->left + con.curFont->charWidths[' '];\n\n"
        "\tif( Con_SteamOn( ))\n\t{\n\t\tint maxw = 0, top = cst.win.bottom;\n\n\t\trow = (int)( 15.4f * con_steamu + 0.5f );\n\t\trows = Q_min( con_match.count, CON_MATCHES );\n\n"
        "\t\tfor( int i = 0; i < rows; i++ )\n\t\t{\n\t\t\tchar line[140];\n\t\t\tint w = 0;\n\n"
        "\t\t\tQ_snprintf( line, sizeof( line ), \"%s %s\", con_match.name[i], con_match.value[i] );\n"
        "\t\t\tCL_DrawStringLen( con.curFont, line, &w, NULL, 0 );\n\t\t\tmaxw = Q_max( maxw, w );\n\t\t}\n\n"
        "\t\twidth = maxw + CS_U( 12 );\n\t\tleft = cst.entry.left;\n\n"
        "\t\t// no room under the window (on-screen keyboard, small screen): go above the entry box instead\n"
        "\t\tif( top + rows * row > refState.height )\n\t\t{\n"
        "\t\t\trows = Q_min( rows, ( cst.entry.top - CS_U( 2 ) - cst.win.top ) / row );\n"
        "\t\t\ttop = cst.entry.top - CS_U( 2 ) - rows * row;\n\t\t}\n\n"
        "\t\tbottom = top + rows * row;\n\t}\n\n\tif( rows <= 0 )\n\t\treturn;")
    rep("\tref.dllFuncs.FillRGBA( kRenderTransTexture, left - 2, bottom - rows * row - 2, width + 4, rows * row + 4, 120, 130, 110, 255 );\n\tref.dllFuncs.FillRGBA( kRenderTransTexture, left, bottom - rows * row, width, rows * row, 12, 14, 10, 245 );",
        "\tif( Con_SteamOn( ))\n\t{\n\t\twrect_t box;\n\n\t\tCS_SetRect( &box, left, bottom - rows * row, left + width, bottom );\n\t\tCS_SkinRect( CS_SKIN_POPUP, &box, 255 );\n\t}\n"
        "\telse\n\t{\n\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, left - 2, bottom - rows * row - 2, width + 4, rows * row + 4, 120, 130, 110, 255 );\n"
        "\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, left, bottom - rows * row, width, rows * row, 12, 14, 10, 245 );\n\t}")
    rep("\t\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, width, row, 150, 136, 48, 255 );",
        "\t\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, width, row, cs_SelectionBG[0], cs_SelectionBG[1], cs_SelectionBG[2], 255 );")
    rep("CL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top + ( row - ch ) / 2, line, g_color_table[7], con.curFont, 0 );",
        "CL_DrawString( rc->left + ( Con_SteamOn( ) ? CS_U( 5 ) : con.curFont->charWidths[' '] ), rc->top + ( Con_SteamOn( ) ? CS_U( 1 ) : ( row - ch ) / 2 ), line,\n\t\t\tCon_SteamOn( ) ? ( i == con_match.sel ? cs_BrightText : cs_BaseText ) : g_color_table[7], con.curFont, 0 );")

    # dragging the title bar / grip
    rep("\tcon.mouse_x = x;\n\tcon.mouse_y = y;\n\n\tif( !con.sel.dragging )",
        "\tcon.mouse_x = x;\n\tcon.mouse_y = y;\n\n\tif( cs_drag )\n\t{\n\t\tif( Key_IsDown( K_MOUSE1 ))\n\t\t\tCon_SteamDragMove( x, y );\n\t\telse cs_drag = 0;\n\t\treturn;\n\t}\n\n\tif( !con.sel.dragging )")

    # the input echo reads "] cmd" like the Steam console
    rep("\t\tCon_Printf( \">%s\\n\", con.input.buffer );",
        "\t\tif( Con_SteamOn( ))\n\t\t\tCon_Printf( \"] %s\\n\", con.input.buffer );\n\t\telse Con_Printf( \">%s\\n\", con.input.buffer );")

    # popup list: names that start with the typed text first, then names that only contain it
    rep("\tchar value[CON_MATCHES][64];\n", "\tchar value[CON_MATCHES][64];\n\tbyte prefixed[CON_MATCHES];\t// 1 = starts with the typed text\n")
    rep("\tif( Q_strnicmp( name, con_match.prefix, Q_strlen( con_match.prefix )))\n\t\treturn;\n\n\t// keep the first few in alphabetical order\n\tint i = con_match.count;\n\n\twhile( i > 0 && Q_stricmp( name, con_match.name[i - 1] ) < 0 )\n\t\ti--;\n",
        "\tbyte pre = !Q_strnicmp( name, con_match.prefix, Q_strlen( con_match.prefix ));\n\n\t// the Steam console also lists names that only contain the text, after the ones that start with it\n\tif( !pre && ( !Con_SteamOn( ) || !Q_stristr( name, con_match.prefix )))\n\t\treturn;\n\n\t// keep the first few: names starting with the text first, each group in alphabetical order\n\tint i = con_match.count;\n\n\twhile( i > 0 && ( pre > con_match.prefixed[i - 1] || ( pre == con_match.prefixed[i - 1] && Q_stricmp( name, con_match.name[i - 1] ) < 0 )))\n\t\ti--;\n")
    rep("\t\tmemcpy( con_match.value[j], con_match.value[j - 1], sizeof( con_match.value[0] ));\n",
        "\t\tmemcpy( con_match.value[j], con_match.value[j - 1], sizeof( con_match.value[0] ));\n\t\tcon_match.prefixed[j] = con_match.prefixed[j - 1];\n")
    rep("\tQ_strncpy( con_match.value[i], value, sizeof( con_match.value[0] ));\n",
        "\tQ_strncpy( con_match.value[i], value, sizeof( con_match.value[0] ));\n\tcon_match.prefixed[i] = pre;\n")

    # CS 1.6 cursor: a thin upright bar in the console
    rep("\tCL_DrawCharacter( x + curPos, y, host.key_overstrike ? '|' : '_', colorDefault, con.curFont, 0 );",
        "\tif( Con_SteamOn( ) && cls.key_dest == key_console )\n\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, x + curPos + CS_U( 1 ), y + CS_U( 1 ), CS_U( host.key_overstrike ? 3 : 1 ), con.curFont->charHeight,\n\t\t\tcs_BrightText[0], cs_BrightText[1], cs_BrightText[2], 255 );\n\telse CL_DrawCharacter( x + curPos, y, host.key_overstrike ? '|' : '_', colorDefault, con.curFont, 0 );")

    # taps
    rep("\tswitch( Con_ButtonAt( con.mouse_x, con.mouse_y ))\n\t{\n\tcase CON_BUTTON_SELECT_ALL:",
        """\tif( Con_SteamOn( ))
	{
		if( CS_In( &cst.close, con.mouse_x, con.mouse_y ))
		{
			Con_ToggleConsole_f( );
			return;
		}

		if( CS_In( &cst.submit, con.mouse_x, con.mouse_y ))
		{
			Key_Console( K_ENTER );
			return;
		}

		if( Con_SteamDragStart( con.mouse_x, con.mouse_y ))
			return;

		if( Con_SteamScrollClick( con.mouse_x, con.mouse_y ))
			return;
	}

	switch( Con_ButtonAt( con.mouse_x, con.mouse_y ))
	{
	case CON_BUTTON_SELECT_ALL:""")
    rep("return cls.key_dest == key_console && ( Con_ButtonAt( x, y ) >= 0 || Con_MatchAt( x, y ) >= 0 );",
        "return cls.key_dest == key_console && ( Con_ButtonAt( x, y ) >= 0 || Con_MatchAt( x, y ) >= 0\n\t\t|| ( Con_SteamOn( ) && ( CS_In( &cst.close, x, y ) || CS_In( &cst.submit, x, y ) || CS_In( &cst.sbar, x, y )\n\t\t|| CS_In( &cst.grip, x, y ) || ( CS_In( &cst.title, x, y ) && Con_ButtonAt( x, y ) < 0 ))));")

    # title bar buttons in Steam style
    rep("\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, rc->right - rc->left, rc->bottom - rc->top, 0, 0, 0, 160 );\n\t\tCL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top, con_buttons[i], color, con.curFont, 0 );",
        """\t\tif( Con_SteamOn( ))
		{
			if( !con_steambuttons.value )
				continue;

			CS_Box( rc, cs_ControlBG, 255 );
			if( CS_Pressed( rc )) CS_Inset( rc, con_steamk );
			else CS_Raised( rc, con_steamk );
			CS_Text( rc->left + con.curFont->charWidths[' '], rc->top, con_buttons[i],
				( i == CON_BUTTON_COPY && !Con_HasSelection( )) ? cs_DisabledText : cs_BaseText );
			continue;
		}

		ref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, rc->right - rc->left, rc->bottom - rc->top, 0, 0, 0, 160 );
		CL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top, con_buttons[i], color, con.curFont, 0 );""")

    # hidden by default (the reference window has none): no drawing and no invisible hit areas
    rep("\t\tright = rc->left - pad;\n\t}\n}\n",
        "\t\tright = rc->left - pad;\n\t}\n\n\tif( Con_SteamOn( ) && !con_steambuttons.value )\n\t\tmemset( con.buttons, 0, sizeof( con.buttons ));\n}\n")

    # selection color
    rep("x2 - x1, con.curFont->charHeight, 60, 100, 180, 160 );",
        "x2 - x1, con.curFont->charHeight, Con_SteamOn( ) ? 149 : 60, Con_SteamOn( ) ? 136 : 100, Con_SteamOn( ) ? 49 : 180, Con_SteamOn( ) ? 255 : 160 );")

    # main draw: no full-screen picture in game, window instead
    rep("\tref.dllFuncs.R_DrawStretchPic( 0, lines - refState.width * 3 / 4, refState.width, refState.width * 3 / 4, 0, 0, 1, 1, con.background );",
        "\tif( !Con_SteamOn( ) || cls.state != ca_active )\n\t\tref.dllFuncs.R_DrawStretchPic( 0, lines - refState.width * 3 / 4, refState.width, refState.width * 3 / 4, 0, 0, 1, 1, con.background );")
    rep("\tbyte bgalpha = (byte)( bound( 0.15f, con_alpha.value, 1.0f ) * 255 );",
        "\tbyte bgalpha = Con_SteamOn( ) ? 255 : (byte)( bound( 0.15f, con_alpha.value, 1.0f ) * 255 );")
    rep("\tif( !con.curFont || !host.allow_console )\n\t\treturn; // nothing to draw\n\n\twrect_t safe;\n\tCon_GetSafeArea( lines, &safe );",
        """\tif( !con.curFont || !host.allow_console )
		return; // nothing to draw

	wrect_t safe;
	Con_GetHistoryArea( lines, &safe );

	if( Con_SteamOn( ))
	{
		// pictures behind the window only when there is no game, so the window stands out
		if( cls.state != ca_active )
			ref.dllFuncs.FillRGBA( kRenderTransTexture, 0, 0, refState.width, refState.height, 0, 0, 0, 110 );

		MakeRGBA( g_color_table[7], cs_BaseText[0], cs_BaseText[1], cs_BaseText[2], 255 );
		Con_SteamDrawFrame( );
	}""")
    rep("\t\tint\trows = ( ymax - safe.top ) / con.curFont->charHeight - 2; // one row is taken by backscroll arrows",
        "\t\tint\trows = ( ymax - safe.top ) / con.curFont->charHeight - 2; // one row is taken by backscroll arrows\n\n\t\tcon_steam_rows = Q_max( 1, rows );")
    rep("\t// draw the input prompt, user text, and cursor if desired\n\tCon_DrawInput( &safe );",
        "\tif( Con_SteamOn( ))\n\t\tCon_SteamDrawScrollbar( );\n\n\t// draw the input prompt, user text, and cursor if desired\n\tCon_DrawInput( &safe );")
    open(p, "w").write(s)
print("console steam ok")
