# Steam-style menus, stage 2b: read the palette from the player's own game data.
# resource/TrackerScheme.res, SourceScheme.res and ClientScheme.res (all in cstrike/resource)
# are parsed at menu start-up. Anything not found keeps the built-in default, so the menu
# looks right without those files too. `ui_scheme_dump` in the console shows what was read.
M = "cs16-client/3rdparty/mainui_cpp/"


def load(name):
    return open(M + name).read()


def save(name, s):
    open(M + name, "w").write(s)


def once(s, a, b):
    assert s.count(a) == 1, a[:70]
    return s.replace(a, b, 1)


s = load("BaseMenu.h")
assert "STEAM_BG" in s, "run steam_ui.py first"
if "uiSteamBg" not in s:
    a = s.index("#define STEAM_BG ")
    b = s.index("void UI_DrawSteamBevel(")
    s = s[:a] + '''extern unsigned int uiSteamBg, uiSteamBgDark, uiSteamBgLight, uiSteamBorderLt, uiSteamBorderDk;
extern unsigned int uiSteamText, uiSteamTextSel, uiSteamTextDis;
extern unsigned int uiSteamMenuText, uiSteamMenuArmed, uiSteamMenuPressed;
#define STEAM_BG         uiSteamBg
#define STEAM_BG_DARK    uiSteamBgDark
#define STEAM_BG_LIGHT   uiSteamBgLight
#define STEAM_BORDER_LT  uiSteamBorderLt
#define STEAM_BORDER_DK  uiSteamBorderDk
#define STEAM_TEXT       uiSteamText
#define STEAM_TEXT_SEL   uiSteamTextSel
#define STEAM_TEXT_DIS   uiSteamTextDis
void UI_LoadSteamScheme( void );
''' + s[b:]
    save("BaseMenu.h", s)

s = load("BaseMenu.cpp")
if "UI_LoadSteamScheme" not in s:
    s = once(s, "static int UI_SteamEdge()", r'''// ---- Steam GUI palette, overridable from the player's resource/*.res files ----
unsigned int uiSteamBg = 0xFF4C5844;
unsigned int uiSteamBgDark = 0xFF3E4637;
unsigned int uiSteamBgLight = 0xFF5B6A51;
unsigned int uiSteamBorderLt = 0xFF889180;
unsigned int uiSteamBorderDk = 0xFF282E22;
unsigned int uiSteamText = 0xFFD8DED3;
unsigned int uiSteamTextSel = 0xFFC4B550;
unsigned int uiSteamTextDis = 0xFF8E8E8E;
unsigned int uiSteamMenuText = 0xFFB6B6B6;
unsigned int uiSteamMenuArmed = 0xFFFFFFFF;
unsigned int uiSteamMenuPressed = 0xFFC0BA50;

#define STEAM_SCHEME_MAX 1024
static struct { char section[48]; char key[64]; char val[64]; } s_schemeKV[STEAM_SCHEME_MAX];
static int s_schemeCount = 0;
static int s_schemeFiles = 0;

// KeyValues-style .res: "key" "value" pairs and "section" { ... } blocks
static char *UI_SchemeParse( char *data, const char *section )
{
    char key[128], val[128];

    while( data )
    {
        data = EngFuncs::COM_ParseFile( data, key, sizeof( key ));
        if( !data ) break;
        if( !key[0] ) continue;
        if( !strcmp( key, "}" )) return data;
        if( !strcmp( key, "{" ))
        {
            data = UI_SchemeParse( data, section );
            continue;
        }

        char *next = EngFuncs::COM_ParseFile( data, val, sizeof( val ));
        if( !next ) break;

        if( !strcmp( val, "{" ))
        {
            data = UI_SchemeParse( next, key );
            continue;
        }

        data = next;
        if( s_schemeCount < STEAM_SCHEME_MAX )
        {
            Q_strncpy( s_schemeKV[s_schemeCount].section, section, sizeof( s_schemeKV[0].section ));
            Q_strncpy( s_schemeKV[s_schemeCount].key, key, sizeof( s_schemeKV[0].key ));
            Q_strncpy( s_schemeKV[s_schemeCount].val, val, sizeof( s_schemeKV[0].val ));
            s_schemeCount++;
        }
    }

    return data;
}

static const char *UI_SchemeFind( const char *key )
{
    for( int i = 0; i < s_schemeCount; i++ )
        if( !stricmp( s_schemeKV[i].key, key ))
            return s_schemeKV[i].val;
    return NULL;
}

// a value is either "r g b a" or the name of another colour
static bool UI_SchemeColor( const char *key, unsigned int *out )
{
    const char *v = UI_SchemeFind( key );

    for( int hop = 0; v && hop < 3; hop++ )
    {
        int r, g, b;
        if( sscanf( v, "%d %d %d", &r, &g, &b ) == 3 )
        {
            r = bound( 0, r, 255 );
            g = bound( 0, g, 255 );
            b = bound( 0, b, 255 );
            *out = 0xFF000000u | ( r << 16 ) | ( g << 8 ) | b;
            return true;
        }
        v = UI_SchemeFind( v );
    }

    return false;
}

static int UI_SchemeLum( unsigned int c )
{
    return ((( c >> 16 ) & 255 ) * 30 + (( c >> 8 ) & 255 ) * 59 + ( c & 255 ) * 11 ) / 100;
}

static unsigned int UI_SchemeScale( unsigned int c, int pct )
{
    int r = bound( 0, (int)(( c >> 16 ) & 255 ) * pct / 100, 255 );
    int g = bound( 0, (int)(( c >> 8 ) & 255 ) * pct / 100, 255 );
    int b = bound( 0, (int)( c & 255 ) * pct / 100, 255 );
    return 0xFF000000u | ( r << 16 ) | ( g << 8 ) | b;
}

static bool UI_SchemePick( unsigned int *dst, const char *slot, const char * const *keys, int minLum, int maxLum )
{
    for( ; *keys; keys++ )
    {
        unsigned int c;
        int l;

        if( !UI_SchemeColor( *keys, &c ))
            continue;

        l = UI_SchemeLum( c );
        if( l < minLum || l > maxLum )
            continue;

        *dst = c;
        Con_Printf( "Steam scheme: %s <- %s (%08X)\n", slot, *keys, c );
        return true;
    }

    return false;
}

void UI_LoadSteamScheme( void )
{
    static const char * const files[] =
    {
        "resource/TrackerScheme.res", "resource/SourceScheme.res", "resource/ClientScheme.res", NULL
    };
    static const char * const kBg[] = { "ControlBG", "Button.BgColor", "Frame.BgColor", "BgColor", "WindowBG", NULL };
    static const char * const kBgDark[] = { "ControlDarkBG", "Frame.OutOfFocusBgColor", "TitleBar.BgColor", "WindowDarkBG", NULL };
    static const char * const kBgLight[] = { "ControlLightBG", "Button.ArmedBgColor", "WindowLightBG", NULL };
    static const char * const kLt[] = { "BorderBright", "Border.Bright", NULL };
    static const char * const kDk[] = { "BorderDark", "Border.Dark", NULL };
    static const char * const kText[] = { "BaseText", "Label.TextColor", "Button.TextColor", "FgColor", NULL };
    static const char * const kSel[] = { "MainMenu.DepressedTextColor", "Button.DepressedTextColor", "BrightControlText", NULL };
    static const char * const kDis[] = { "DisabledText1", "Button.DisabledFgColor1", "DullText", NULL };
    static const char * const kMenu[] = { "MainMenu.TextColor", NULL };
    static const char * const kArmed[] = { "MainMenu.ArmedTextColor", NULL };
    static const char * const kPressed[] = { "MainMenu.DepressedTextColor", NULL };
    bool gotDark, gotLight;

    s_schemeCount = 0;
    s_schemeFiles = 0;

    for( int i = 0; files[i]; i++ )
    {
        int len = 0;
        char *buf = (char *)EngFuncs::COM_LoadFile( files[i], &len );

        if( !buf )
            continue;

        UI_SchemeParse( buf, "" );
        EngFuncs::COM_FreeFile( buf );
        s_schemeFiles++;
        Con_Printf( "Steam scheme: read %s\n", files[i] );
    }

    if( !s_schemeCount )
        return; // no scheme files in the game data: keep the built-in palette

    UI_SchemePick( &uiSteamBg, "background", kBg, 20, 170 );
    gotDark = UI_SchemePick( &uiSteamBgDark, "dark background", kBgDark, 0, 150 );
    gotLight = UI_SchemePick( &uiSteamBgLight, "light background", kBgLight, 20, 200 );
    UI_SchemePick( &uiSteamBorderLt, "border light", kLt, 60, 255 );
    UI_SchemePick( &uiSteamBorderDk, "border dark", kDk, 0, 120 );
    UI_SchemePick( &uiSteamText, "text", kText, 130, 255 );
    UI_SchemePick( &uiSteamTextSel, "pressed text", kSel, 60, 255 );
    UI_SchemePick( &uiSteamTextDis, "disabled text", kDis, 40, 200 );
    UI_SchemePick( &uiSteamMenuText, "main menu text", kMenu, 60, 255 );
    UI_SchemePick( &uiSteamMenuArmed, "main menu armed", kArmed, 60, 255 );
    UI_SchemePick( &uiSteamMenuPressed, "main menu pressed", kPressed, 60, 255 );

    // derive what the files did not give
    if( !gotDark ) uiSteamBgDark = UI_SchemeScale( uiSteamBg, 82 );
    if( !gotLight ) uiSteamBgLight = UI_SchemeScale( uiSteamBg, 118 );
}

// console: ui_scheme_dump -- list what was read, to find the right key names
static void UI_SteamSchemeDump_f( void )
{
    UI_LoadSteamScheme();
    Con_Printf( "Steam scheme: %d files, %d keys\n", s_schemeFiles, s_schemeCount );
    for( int i = 0; i < s_schemeCount; i++ )
        Con_Printf( "[%s] %s = %s\n", s_schemeKV[i].section, s_schemeKV[i].key, s_schemeKV[i].val );
}

ADD_COMMAND( ui_scheme_dump, UI_SteamSchemeDump_f );

static int UI_SteamEdge()''')
    s = once(s, "\tuiStatic.hideBanners = czds;\n", "\tuiStatic.hideBanners = czds;\n\tUI_LoadSteamScheme();\n")
    save("BaseMenu.cpp", s)

# window title comes from the game's own liblist.gam
for f in ("controls/MessageBox.cpp", "controls/YesNoMessageBox.cpp"):
    s = load(f)
    if '"Counter-Strike"' in s:
        save(f, once(s, '"Counter-Strike"', "gMenu.m_gameinfo.title"))

# the stage-1 main menu list uses the MainMenu.* colours from the scheme too
s = load("menus/Main.cpp")
if "CCsdItem" in s and "uiSteamMenuText" not in s:
    s = once(s, "unsigned int col = 0xFFB6B6B6;", "unsigned int col = uiSteamMenuText;")
    s = once(s, "else if( m_bPressed ) col = 0xFFC0BA50;", "else if( m_bPressed ) col = uiSteamMenuPressed;")
    s = once(s, "else if( focus ) col = 0xFFFFFFFF;", "else if( focus ) col = uiSteamMenuArmed;")
    save("menus/Main.cpp", s)
