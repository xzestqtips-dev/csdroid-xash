# CS-Droid: Steam GameUI-style console window (see overlay/console_steam.inc).
# Run after console_plus.py. Cvars: con_steam 1/0, con_steamalpha 0.2-1.
p = "xash3d-fwgs/engine/client/console.c"
s = open(p).read()

def rep(a, b):
    global s
    assert s.count(a) == 1, a
    s = s.replace(a, b, 1)

if "con_steamfont" not in s:
    inc = open("overlay/console_steam.inc").read()

    # cvars
    rep('static CVAR_DEFINE_AUTO( con_alpha,',
        'static CVAR_DEFINE_AUTO( con_steam, "1", FCVAR_ARCHIVE, "Steam-style console window (0 = classic full-screen console)" );\n'
        'static CVAR_DEFINE_AUTO( con_steamalpha, "0.92", FCVAR_ARCHIVE, "Steam console window opacity, 0.2 - 1" );\n'
        'static CVAR_DEFINE_AUTO( con_alpha,')
    rep('Cvar_RegisterVariable( &con_alpha );',
        'Cvar_RegisterVariable( &con_alpha );\n\tCvar_RegisterVariable( &con_steam );\n\tCvar_RegisterVariable( &con_steamalpha );')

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
        "\tcon.input.widthInChars = Con_SteamOn( ) ? Q_max( 8, ( cst.entry.right - cst.entry.left - 8 * con_steamk ) / charWidth ) : width - buttons;")

    # fonts: Tahoma 16 next to the stock ones
    rep("\t// sets the current font\n\tcon.curFont = &con.chars[fontSize];\n",
        """\t// sets the current font
	con_stdfont = fontSize;

	// Steam console font: Tahoma 16, whole-number scaled for phone screens
	{
		string path;

		con_steamk = bound( 1, (int)( refState.height / 320.0f + 0.5f ), 4 );
		CL_FreeFont( &con_steamfont );
		Q_snprintf( path, sizeof( path ), "steam_%s.fnt", Cvar_VariableString( "con_charset" ));
		Con_LoadVariableWidthFont( path, &con_steamfont, con_steamk, &con_fontrender, TF_FONT|TF_NEAREST );
	}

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
		tx = cst.entry.left + 4 * con_steamk;
		y = cst.entry.top + (( cst.entry.bottom - cst.entry.top ) - con.curFont->charHeight ) / 2;
	}
	else CL_DrawCharacter( safe->left + con.curFont->charWidths[' '], y, ']', g_color_table[7], con.curFont, 0 );

	int x = Field_DrawInputLine( tx, y, &con.input, 255, true );""")
    rep("Field_DrawInputLine( safe->left + con.curFont->charWidths[' ']*2 + x, y, &con.input_completion, 128, false );",
        "Field_DrawInputLine( tx + x, y, &con.input_completion, 128, false );")

    # popup: sits on the entry box, menu colors
    rep("\tint bottom = safe->bottom - ch * 2 - ch / 4;",
        "\tint bottom = Con_SteamOn( ) ? cst.entry.top - con_steamk * 2 : safe->bottom - ch * 2 - ch / 4;")
    rep("\tint width = ( safe->right - safe->left ) * 2 / 3;\n\tint left = safe->left + con.curFont->charWidths[' '];",
        "\tint width = Con_SteamOn( ) ? cst.entry.right - cst.entry.left : ( safe->right - safe->left ) * 2 / 3;\n\tint left = Con_SteamOn( ) ? cst.entry.left : safe->left + con.curFont->charWidths[' '];")
    rep("\tref.dllFuncs.FillRGBA( kRenderTransTexture, left - 2, bottom - rows * row - 2, width + 4, rows * row + 4, 120, 130, 110, 255 );\n\tref.dllFuncs.FillRGBA( kRenderTransTexture, left, bottom - rows * row, width, rows * row, 12, 14, 10, 245 );",
        """\tif( Con_SteamOn( ))
	{
		wrect_t box;

		CS_SetRect( &box, left, bottom - rows * row, left + width, bottom );
		CS_Box( &box, cs_ControlBG, 255 );
		CS_Raised( &box, con_steamk );
	}
	else
	{
		ref.dllFuncs.FillRGBA( kRenderTransTexture, left - 2, bottom - rows * row - 2, width + 4, rows * row + 4, 120, 130, 110, 255 );
		ref.dllFuncs.FillRGBA( kRenderTransTexture, left, bottom - rows * row, width, rows * row, 12, 14, 10, 245 );
	}""")
    rep("\t\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, width, row, 150, 136, 48, 255 );",
        "\t\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, width, row, 149, 136, 49, 255 );")
    rep("CL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top + ( row - ch ) / 2, line, g_color_table[7], con.curFont, 0 );",
        "CL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top + ( row - ch ) / 2, line,\n\t\t\tCon_SteamOn( ) ? ( i == con_match.sel ? cs_BrightText : cs_DimText ) : g_color_table[7], con.curFont, 0 );")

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

		if( Con_SteamScrollClick( con.mouse_x, con.mouse_y ))
			return;
	}

	switch( Con_ButtonAt( con.mouse_x, con.mouse_y ))
	{
	case CON_BUTTON_SELECT_ALL:""")
    rep("return cls.key_dest == key_console && ( Con_ButtonAt( x, y ) >= 0 || Con_MatchAt( x, y ) >= 0 );",
        "return cls.key_dest == key_console && ( Con_ButtonAt( x, y ) >= 0 || Con_MatchAt( x, y ) >= 0\n\t\t|| ( Con_SteamOn( ) && ( CS_In( &cst.close, x, y ) || CS_In( &cst.submit, x, y ) || CS_In( &cst.sbar, x, y ))));")

    # title bar buttons in Steam style
    rep("\t\tref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, rc->right - rc->left, rc->bottom - rc->top, 0, 0, 0, 160 );\n\t\tCL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top, con_buttons[i], color, con.curFont, 0 );",
        """\t\tif( Con_SteamOn( ))
		{
			CS_Box( rc, cs_ControlBG, 255 );
			if( CS_Pressed( rc )) CS_Inset( rc, con_steamk );
			else CS_Raised( rc, con_steamk );
			CS_Text( rc->left + con.curFont->charWidths[' '], rc->top, con_buttons[i],
				( i == CON_BUTTON_COPY && !Con_HasSelection( )) ? cs_DisabledText : cs_BaseText );
			continue;
		}

		ref.dllFuncs.FillRGBA( kRenderTransTexture, rc->left, rc->top, rc->right - rc->left, rc->bottom - rc->top, 0, 0, 0, 160 );
		CL_DrawString( rc->left + con.curFont->charWidths[' '], rc->top, con_buttons[i], color, con.curFont, 0 );""")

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
