# Steam-style main menu, stage 1: plain text list at lower left, logo above it.
p = "cs16-client/3rdparty/mainui_cpp/menus/Main.cpp"
s = open(p).read()
if "CCsdLogo" not in s:
    def rep(a, b, n=1):
        global s
        assert s.count(a) >= 1, a[:60]
        s = s.replace(a, b) if n == 0 else s.replace(a, b, n)

    rep('#include "MovieBanner.h"\n', '''#include "MovieBanner.h"
#include "Action.h"
#include "FontManager.h"

// MainMenu.* colours from TrackerScheme.res
class CCsdItem : public CMenuAction
{
public:
\tvoid Draw() override
\t{
\t\tbool focus = iFlags & ( QMF_HASMOUSEFOCUS | QMF_HASKEYBOARDFOCUS );
\t\tunsigned int col = 0xFFB6B6B6;
\t\tif( iFlags & QMF_GRAYED ) col = uiColorDkGrey;
\t\telse if( m_bPressed ) col = 0xFFC0BA50;
\t\telse if( focus ) col = 0xFFFFFFFF;
\t\tUI_DrawString( font, m_scPos, m_scSize, szName, col, m_scChSize, QM_LEFT, ETF_NOSIZELIMIT | ETF_FORCECOL );
\t}
};

// wordmark from the player's own cstrike/resource folder
class CCsdLogo : public CMenuBaseItem
{
public:
\tCCsdLogo() { iFlags = QMF_INACTIVE; }
\tvoid Draw() override
\t{
\t\tif( EngFuncs::FileExists( "resource/game_menu.tga", false ))
\t\t\tUI_DrawPic( m_scPos, m_scSize, uiColorWhite, "resource/game_menu.tga", QM_DRAWTRANS );
\t}
};
''')
    for n in ("console", "resumeGame", "disconnect", "newGame", "hazardCourse", "configuration",
              "saveRestore", "worldMap", "multiPlayer", "customGame", "readme", "previews", "quit"):
        import re
        s, c = re.subn(r"CMenuPicButton(\s+)%s;" % n, r"CCsdItem\g<1>%s;" % n, s)
        assert c == 1, n
    s = re.sub(r"\n[ \t]*\w+\.SetPicture\( PC_\w+ \);", "", s)
    s = re.sub(r"\n[ \t]*\w+\.iFlags \|= QMF_NOTIFY;", "", s)

    # no animated banner / logo movie on the main menu
    a = s.index("\tif( FBitSet( gMenu.m_gameinfo.flags, GFL_ANIMATED_TITLE ))")
    b = s.index("\tdialog.Link( this );")
    s = s[:a] + "\tAddItem( logo );\n\n" + s[b:]
    rep("\tCMenuMovieBanner movieBanner;\n", "\tCMenuMovieBanner movieBanner;\n\tCCsdLogo logo;\n")
    # touch devices have no window to minimise or close
    rep("\tAddItem( minimizeBtn );\n\tAddItem( quitButton );\n", "")

    # same entries and order as GameMenu.res
    rep("\tif ( bShowNewGame )\n\t\tAddItem( newGame );", "\tAddItem( newGame );")
    rep('newGame.SetNameAndStatus( L( "GameUI_NewGame" ), L( "StringsList_189" ) );',
        'newGame.SetNameAndStatus( "New Game", NULL );')
    rep("newGame.onReleased = UI_NewGame_Menu;", "newGame.onReleased = UI_CreateGame_Menu;")
    rep('multiPlayer.SetNameAndStatus( L( "GameUI_Multiplayer" ), L( "StringsList_198" ) );',
        'multiPlayer.SetNameAndStatus( "Find Servers", NULL );\n\tEngFuncs::CvarSetValue( "ui_renderworld", 1 );')
    rep("multiPlayer.onReleased = UI_MultiPlayer_Menu;", "multiPlayer.onReleased = UI_LanGame_Menu;")

    a = s.index("void CMenuMain::VidInit( bool connected )")
    b = s.index("\tif( connected && single )", a)
    s = s[:a] + '''void CMenuMain::VidInit( bool connected )
{
\t// measured from a 1024x768 PC screenshot; the virtual screen is 768 high
\tconst int x = 33, step = 28;
\tint y = 676;
\tbool single = gpGlobals->maxClients < 2;

\tauto style = [&]( CCsdItem &item, int ix, int iy, int w )
\t{
\t\titem.SetRect( ix, iy, w, step );
\t\titem.charSize = 17;
\t\t// the stb renderer adds 4 px to the height it is given
\t\titem.font = CFontBuilder( "Verdana", (int)( 17 * uiStatic.scaleY + 0.5f ) - 4, 700 ).Create();
\t};

\tauto place = [&]( CCsdItem &item, bool show )
\t{
\t\titem.SetVisibility( show );
\t\tif( !show )
\t\t\treturn;
\t\tstyle( item, x, y, 260 );
\t\ty -= step;
\t};

\t// bottom to top, as in GameMenu.res
\tplace( quit, true );
\tplace( configuration, true );
\tplace( multiPlayer, true );
\tplace( newGame, true );
\tsaveRestore.SetVisibility( false );
\ty -= step; // blank separator entry
\tplace( disconnect, connected && !single );
\tplace( resumeGame, connected );

\t// phones have no ~ key, so the console sits where the PC has "Servers"
\tstyle( console, uiStatic.width - 115, 670, 90 );

\tlogo.SetRect( x, 719, 207, 32 );

''' + s[b:]
    open(p, "w").write(s)

# CS 1.6 fonts: Verdana Bold for the main menu, Tahoma elsewhere. Both are read from
# cstrike/gfx/fonts/ when the player supplies them; otherwise free fallbacks are used.
p = "cs16-client/3rdparty/mainui_cpp/font/FontManager.cpp"
s = open(p).read()
if "verdanab" not in s:
    a = s.index('\tif( !strcmp( name, "Trebuchet MS" ))')
    b = s.index("\treturn false;\n}", a)
    s = s[:a] + '''\tconst char *path = NULL;

\tif( !strcmp( name, "Verdana" ))
\t{
\t\tpath = EngFuncs::FileExists( "gfx/fonts/verdanab.ttf", false )
\t\t\t? "gfx/fonts/verdanab.ttf" : "gfx/fonts/csd_menu_bold.ttf";
\t}
\telse if( !strcmp( name, "Trebuchet MS" ))
\t{
\t\tpath = EngFuncs::FileExists( "gfx/fonts/tahoma.ttf", false )
\t\t\t? "gfx/fonts/tahoma.ttf" : "gfx/fonts/FiraSans-Regular.ttf";
\t}
\telse if( !strcmp( name, "Tahoma" ))
\t\tpath = "gfx/fonts/tahoma.ttf";

\tif( path )
\t{
\t\tQ_strncpy( dataFile, path, dataFileChars );
\t\treturn true;
\t}

''' + s[b:]
    open(p, "w").write(s)

# full-screen stretched background, no version text, dimmed game behind the pause menu
p = "cs16-client/3rdparty/mainui_cpp/controls/BackgroundBitmap.cpp"
s = open(p).read()
if "0x9C000000" not in s:
    a = "UI_FillRect( m_scPos, m_scSize, uiColorBlack );"
    assert a in s
    s = s.replace(a, "UI_FillRect( m_scPos, m_scSize, 0x9C000000 ); // MainMenu.Backdrop", 1)
    a = "if( ui_background_stretch->value )"
    assert a in s
    s = s.replace(a, "if( ui_background_stretch->value || s_state == DRAW_STEAM )", 1)
    a = s.index("\t// print CS16Client version")
    b = s.index("bool CMenuBackgroundBitmap::LoadSteamBackground")
    s = s[:a].rstrip() + "\n}\n\n" + s[b:]
    open(p, "w").write(s)

# the player page moves under Options, where CS 1.6 keeps it
p = "cs16-client/3rdparty/mainui_cpp/menus/Configuration.cpp"
s = open(p).read()
if "UI_PlayerSetup_Menu" not in s:
    a = '\tAddButton( L( "Done" )'
    assert a in s
    s = s.replace(a, '\tAddButton( L( "GameUI_Multiplayer" ), L( "Player name and model." ),\n\t\tPC_CUSTOMIZE, UI_PlayerSetup_Menu, QMF_NOTIFY );\n' + a, 1)
    open(p, "w").write(s)
