# Steam-style menus, stage 3: every sub-page sits in a grey-green window with a
# title bar, replacing the Half-Life banner art. Run after steam_ui.py.
p = "cs16-client/3rdparty/mainui_cpp/controls/Framework.cpp"
s = open(p).read()


def once(s, a, b):
    assert s.count(a) == 1, a[:70]
    return s.replace(a, b, 1)


if "UI_SteamTitle" not in s:
    s = once(s, "CMenuFramework::CMenuFramework( const char *name )", '''// window title for each page; NULL = no window (the main menu)
static const char *UI_SteamTitle( const char *name )
{
\tstatic const char * const titles[][2] =
\t{
\t\t{ "CMenuOptions", "Options" },
\t\t{ "CMenuControls", "Keyboard" },
\t\t{ "CAdvancedControls", "Mouse" },
\t\t{ "CMenuAudio", "Audio" },
\t\t{ "CMenuVideo", "Video" },
\t\t{ "CMenuVidOptions", "Video" },
\t\t{ "CMenuVidModes", "Video Modes" },
\t\t{ "CMenuPlayerSetup", "Multiplayer" },
\t\t{ "CMenuCrosshair", "Crosshair" },
\t\t{ "CMenuCreateGame", "Create Server" },
\t\t{ "CMenuServerBrowser", "Find Servers" },
\t\t{ "CMenuServerInfo", "Game Info" },
\t\t{ "CMenuTouch", "Touch" },
\t\t{ "CMenuTouchOptions", "Touch Options" },
\t\t{ "CMenuTouchButtons", "Touch Buttons" },
\t\t{ "CCsdView", "View Settings" },
\t};

\tif( !strcmp( name, "CMenuMain" ) || !strcmp( name, "CMenuTouchEdit" ))
\t\treturn NULL;

\tfor( size_t i = 0; i < sizeof( titles ) / sizeof( titles[0] ); i++ )
\t\tif( !strcmp( name, titles[i][0] ))
\t\t\treturn titles[i][1];

\treturn "Counter-Strike";
}

CMenuFramework::CMenuFramework( const char *name )''')

    s = once(s, "\tCMenuBaseItem *item;\n\n\tBaseClass::Draw();\n", '''\tCMenuBaseItem *item;

\tconst char *title = UI_SteamTitle( szName );
\tif( title )
\t{
\t\tUI_DrawSteamWindow( m_scPos.x + 40 * uiStatic.scaleX, m_scPos.y + 40 * uiStatic.scaleY,
\t\t\tm_scSize.w - 80 * uiStatic.scaleX, m_scSize.h - 56 * uiStatic.scaleY, L( title ));
\t}

\tBaseClass::Draw();
''')

    # no Half-Life banner art: the title bar replaces it
    s = once(s, "\tif( uiStatic.hideBanners )\n\t\treturn;\n\n\tif( image.IsValid() )",
             "\treturn; // Steam windows have a title bar instead\n\n\tif( image.IsValid() )")
    open(p, "w").write(s)
