#!/usr/bin/env python3
"""CS 1.6 look for cs16-client's mainui_cpp. Usage: patch_mainui.py <mainui_cpp dir>"""
import sys, re
root = sys.argv[1]

def edit(rel, pairs):
    p = f"{root}/{rel}"
    s = open(p).read()
    for old, new in pairs:
        if old not in s:
            sys.exit(f"patch_mainui: anchor not found in {rel}:\n{old}")
        s = s.replace(old, new, 1)
    open(p, "w").write(s)

# text-mode buttons everywhere (no WON bitmaps), banners hidden: CS 1.6 VGUI style
edit("BaseMenu.cpp", [
    ("uiStatic.renderPicbuttonText = ( gMenu.m_gameinfo.flags & GFL_RENDER_PICBUTTON_TEXT ) || czds;",
     "uiStatic.renderPicbuttonText = true;"),
    ("uiStatic.hideBanners = czds;", "uiStatic.hideBanners = true;"),
])

# console: floating window instead of switching to the engine console screen
edit("menus/Main.cpp", [
    ('#define ART_MINIMIZE_N', 'void UI_CSConsole_Menu( void );\nvoid CSRes_Init( CMenuFramework *fw );\nbool CSRes_Active( void );\nint  CSRes_Layout( int x, int bottomY, bool connected, int maxClients );\n\n#define ART_MINIMIZE_N'),
    ("\tAddItem( quitButton );\n}", "\tAddItem( quitButton );\n\n\t// GameMenu.res from the game data replaces the stock list when present\n\tCSRes_Init( this );\n}"),
    ("\t\tsaveRestore.onReleased = UI_LoadGame_Menu;\n\t}\n}", """\t\tsaveRestore.onReleased = UI_LoadGame_Menu;
	}

	if( CSRes_Active( ))
	{
		CMenuBaseItem *stock[] = { &resumeGame, &disconnect, &newGame, &hazardCourse, &configuration,
			&saveRestore, &worldMap, &multiPlayer, &customGame, &readme, &previews, &quit };

		for( CMenuBaseItem *it : stock )
			it->SetVisibility( false );

		console.SetCoord( hoffset, CSRes_Layout( hoffset, previews_voffset, connected, (int)gpGlobals->maxClients ));
	}
}"""),
    ("console.SetVisibility( gpGlobals->developer );", "console.SetVisibility( true );"),
    ("""	SET_EVENT_MULTI( console.onReleased,
	{
		UI_SetActiveMenu( false );
		EngFuncs::KEY_SetDest( KEY_CONSOLE );
	});""", "	console.onReleased = UI_CSConsole_Menu;"),
    ("""	if( gpGlobals->developer )
	{
		if( !console.IsVisible( ))
			console.Show();
	}
	else
	{
		if( console.IsVisible( ))
			console.Hide();
	}
""", """	if( !console.IsVisible( ))
		console.Show();
"""),
])

# Android options live in the CS 1.6 options menu
edit("menus/Configuration.cpp", [
    ("""	AddButton( L( "Done" ), L( "Go back to the Main Menu." ),""",
     """	AddButton( L( "Touch" ), L( "Touch sensitivity, profiles and buttons." ),
		PC_TOUCH, UI_Touch_Menu, QMF_NOTIFY );
	AddButton( L( "Gamepad" ), L( "Gamepad buttons, sticks and sensitivity." ),
		PC_GAMEPAD, UI_GamePad_Menu, QMF_NOTIFY );
	AddButton( L( "Gyroscope" ), L( "Built-in device gyroscope options." ),
		PC_GYRO, UI_MobileGyro_Menu, QMF_NOTIFY );
	AddButton( L( "Advanced video" ), L( "Renderer and advanced video options." ),
		PC_VID_OPT, UI_VidOptions_Menu, QMF_NOTIFY );
	AddButton( L( "Advanced controls" ), L( "Extra mouse and key options." ),
		PC_ADV_CONTROLS, UI_AdvControls_Menu, QMF_NOTIFY );
	AddButton( L( "Done" ), L( "Go back to the Main Menu." ),"""),
])
edit("menus/Configuration.cpp", [
    ("ADD_MENU( menu_options, CMenuOptions, UI_Options_Menu );",
     "ADD_MENU( menu_options, CMenuOptions, UI_OptionsStock_Menu );"),
])

# colors from ClientScheme.res, applied right after colors.lst
edit("BaseMenu.cpp", [
    ("void UI_ApplyCustomColors( void )\n{", "void CSRes_ApplyScheme( void );\n\nvoid UI_ApplyCustomColors( void )\n{"),
    ("\tUI_ApplyCustomColors ();\n}", "\tUI_ApplyCustomColors ();\n\tCSRes_ApplyScheme ();\n}"),
])
print("mainui patched")
