# Steam-style controls, stage 2: bevelled buttons, square checkboxes, Steam sliders,
# sunken text fields and grey-green dialog windows with a title bar.
# Palette comes from CS 1.6's SourceScheme.res. Change the STEAM_* defines to tune it.
M = "cs16-client/3rdparty/mainui_cpp/"


def load(name):
    return open(M + name).read()


def save(name, s):
    open(M + name, "w").write(s)


def once(s, a, b):
    assert s.count(a) == 1, a[:70]
    return s.replace(a, b, 1)


s = load("BaseMenu.h")
if "STEAM_BG" not in s:
    s = once(s, "void UI_FillRect( int x, int y, int w, int h, const unsigned int color );",
             '''// Steam GUI palette (CS 1.6 SourceScheme.res), ARGB
#define STEAM_BG         0xFF4C5844
#define STEAM_BG_DARK    0xFF3E4637
#define STEAM_BG_LIGHT   0xFF5B6A51
#define STEAM_BORDER_LT  0xFF889180
#define STEAM_BORDER_DK  0xFF282E22
#define STEAM_TEXT       0xFFD8DED3
#define STEAM_TEXT_SEL   0xFFC4B550
#define STEAM_TEXT_DIS   0xFF8E8E8E
void UI_DrawSteamBevel( int x, int y, int w, int h, bool sunken, unsigned int fill );
void UI_DrawSteamWindow( int x, int y, int w, int h, const char *title );

void UI_FillRect( int x, int y, int w, int h, const unsigned int color );''')
    save("BaseMenu.h", s)

s = load("BaseMenu.cpp")
if "UI_DrawSteamBevel" not in s:
    s = once(s, "void UI_DrawRectangleExt( int in_x, int in_y, int in_w, int in_h, const unsigned int color, int outlineWidth, int flag )",
             '''static int UI_SteamEdge()
{
    int t = (int)( uiStatic.scaleY + 0.5f );
    return t < 1 ? 1 : t;
}

// filled rectangle with a 3D edge: raised, or sunken when `sunken` is set
void UI_DrawSteamBevel( int x, int y, int w, int h, bool sunken, unsigned int fill )
{
    unsigned int lt = sunken ? STEAM_BORDER_DK : STEAM_BORDER_LT;
    unsigned int dk = sunken ? STEAM_BORDER_LT : STEAM_BORDER_DK;
    int t = UI_SteamEdge();

    UI_FillRect( x, y, w, h, fill );
    UI_FillRect( x, y, w, t, lt );
    UI_FillRect( x, y, t, h, lt );
    UI_FillRect( x, y + h - t, w, t, dk );
    UI_FillRect( x + w - t, y, t, h, dk );
}

// grey-green window with a darker title bar
void UI_DrawSteamWindow( int x, int y, int w, int h, const char *title )
{
    int t = UI_SteamEdge();
    int bar = (int)( 24 * uiStatic.scaleY + 0.5f );

    UI_DrawSteamBevel( x, y, w, h, false, STEAM_BG );
    UI_FillRect( x + t, y + t, w - 2 * t, bar, STEAM_BG_DARK );
    UI_FillRect( x + t, y + t + bar, w - 2 * t, t, STEAM_BORDER_DK );

    if( title && title[0] )
    {
        int pad = (int)( 10 * uiStatic.scaleX + 0.5f );
        int ch = (int)( 15 * uiStatic.scaleY + 0.5f );
        UI_DrawString( uiStatic.hDefaultFont, x + pad, y + t, w - 2 * pad, bar, title,
            STEAM_TEXT, ch, QM_LEFT, ETF_NOSIZELIMIT | ETF_FORCECOL );
    }
}

void UI_DrawRectangleExt( int in_x, int in_y, int in_w, int in_h, const unsigned int color, int outlineWidth, int flag )''')
    save("BaseMenu.cpp", s)

# --- buttons: bevelled rectangle with centred text
s = load("controls/PicButton.cpp")
if "UI_DrawSteamBevel" not in s:
    s = once(s, "\tint a = 0; // CS-Droid: no fade-out\n", '''\t// Steam GUI: bevelled button with centred text
\tif( szName && szName[0] )
\t{
\t\tbool grayed = ( iFlags & QMF_GRAYED ) != 0;
\t\tbool focus = state != BUTTON_NOFOCUS;
\t\tunsigned int col = grayed ? STEAM_TEXT_DIS : ( m_bPressed ? STEAM_TEXT_SEL : ( focus ? 0xFFFFFFFF : STEAM_TEXT ));

\t\tUI_DrawSteamBevel( m_scPos.x, m_scPos.y, m_scSize.w, m_scSize.h, m_bPressed, m_bPressed ? STEAM_BG_DARK : ( focus && !grayed ? STEAM_BG_LIGHT : STEAM_BG ));
\t\tUI_DrawString( font, m_scPos, m_scSize, szName, col, m_scChSize, QM_CENTER, ETF_NOSIZELIMIT | ETF_FORCECOL );
\t\treturn;
\t}

\tint a = 0; // CS-Droid: no fade-out
''')
    save("controls/PicButton.cpp", s)

# --- checkbox: square sunken box with a tick
s = load("controls/CheckBox.cpp")
if "UI_DrawSteamBevel" not in s:
    a = s.index("void CMenuCheckBox::Draw( void )\n{")
    b = s.index("void CMenuCheckBox::UpdateEditable()")
    s = s[:a] + '''void CMenuCheckBox::Draw( void )
{
    uint textflags = ( iFlags & QMF_DROPSHADOW ? ETF_SHADOW : 0 ) | ETF_NOSIZELIMIT | ETF_FORCECOL;
    bool grayed = ( iFlags & QMF_GRAYED ) != 0;
    bool focus = !grayed && ( iFlags & ( QMF_HASMOUSEFOCUS | QMF_HASKEYBOARDFOCUS ));
    unsigned int col = grayed ? STEAM_TEXT_DIS : ( m_bPressed ? STEAM_TEXT_SEL : ( focus ? 0xFFFFFFFF : STEAM_TEXT ));

    UI_DrawString( font, m_scTextPos, m_scTextSize, szName, col, m_scChSize, eTextAlignment, textflags );

    if( szStatusText && iFlags & QMF_NOTIFY )
    {
        Point coord;

        if( szName[0] )
            coord.x = ( uiStatic.buttons_draw_size.w + 40 ) * uiStatic.scaleX;
        else
            coord.x = m_scSize.w + 16 * uiStatic.scaleX;
        coord.x += m_scPos.x;
        coord.y = m_scPos.y + m_scSize.h / 2 - EngFuncs::ConsoleCharacterHeight() / 2;

        int r, g, b;

        UnpackRGB( r, g, b, uiColorHelp );
        EngFuncs::DrawSetTextColor( r, g, b );
        EngFuncs::DrawConsoleString( coord, szStatusText );
    }

    // square box, centred in the old picture rectangle
    int side = m_scSize.h * 5 / 8;
    if( side < 10 ) side = 10;
    if( side > m_scSize.w ) side = m_scSize.w;
    int bx = m_scPos.x + ( m_scSize.w - side ) / 2;
    int by = m_scPos.y + ( m_scSize.h - side ) / 2;

    UI_DrawSteamBevel( bx, by, side, side, true, ( focus || m_bPressed ) ? STEAM_BG : STEAM_BG_DARK );

    if( bChecked )
    {
        unsigned int tick = grayed ? STEAM_TEXT_DIS : STEAM_TEXT_SEL;
        int t = side / 7;
        if( t < 2 ) t = 2;

        // two strokes: short down-right, long up-right
        const float seg[2][4] = { { 0.22f, 0.50f, 0.42f, 0.72f }, { 0.42f, 0.72f, 0.80f, 0.26f } };
        for( int k = 0; k < 2; k++ )
        {
            for( int i = 0; i <= side; i++ )
            {
                float f = (float)i / side;
                int px = bx + (int)(( seg[k][0] + ( seg[k][2] - seg[k][0] ) * f ) * side );
                int py = by + (int)(( seg[k][1] + ( seg[k][3] - seg[k][1] ) * f ) * side );
                UI_FillRect( px, py, t, t, tick );
            }
        }
    }
}

''' + s[b:]
    save("controls/CheckBox.cpp", s)

# --- slider: sunken groove, raised square handle
s = load("controls/Slider.cpp")
if "UI_DrawSteamBevel" not in s:
    a = s.index("\tUI_DrawRectangleExt( m_scPos.x + m_iSliderOutlineWidth / 2,")
    tail = "\t\tUI_DrawPic( sliderX, m_scPos.y, m_scCenterBox.w, m_scSize.h, uiColorWhite, imgSlider );\n"
    b = s.index(tail, a) + len(tail)
    s = s[:a] + '''\t{
\t\tbool focus = eFocusAnimation == QM_HIGHLIGHTIFFOCUS && this == m_pParent->ItemAtCursor();
\t\tint grooveH = m_scSize.h / 4;
\t\tif( grooveH < 4 ) grooveH = 4;
\t\tint grooveY = m_scPos.y + ( m_scSize.h - grooveH ) / 2;

\t\tUI_DrawSteamBevel( m_scPos.x, grooveY, m_scSize.w, grooveH, true, STEAM_BG_DARK );
\t\tUI_DrawSteamBevel( sliderX, m_scPos.y, m_scCenterBox.w, m_scSize.h, false, focus ? STEAM_BG_LIGHT : STEAM_BG );
\t}
''' + s[b:]
    s = once(s, "szName, uiColorHelp, m_scChSize, eTextAlignment, textflags | ETF_FORCECOL );",
             "szName, STEAM_TEXT, m_scChSize, eTextAlignment, textflags | ETF_FORCECOL );")
    save("controls/Slider.cpp", s)

# --- text field: sunken box
s = load("controls/Field.cpp")
if "UI_DrawSteamBevel" not in s:
    s = once(s, '''\t\t// draw the background
\t\tUI_FillRect( newPos, m_scSize, uiInputBgColor );

\t\t// draw the rectangle
\t\tUI_DrawRectangle( newPos, m_scSize, uiInputFgColor );''',
             "\t\tUI_DrawSteamBevel( newPos.x, newPos.y, m_scSize.w, m_scSize.h, true, STEAM_BG_DARK );")
    s = once(s, "szName, uiColorHelp, m_scChSize, QM_LEFT, textflags | ETF_FORCECOL );",
             "szName, STEAM_TEXT, m_scChSize, QM_LEFT, textflags | ETF_FORCECOL );")
    save("controls/Field.cpp", s)

# --- dialogs: window with a title bar
old = '''EngFuncs::FillRGBA( m_scPos.x, m_scPos.y, m_scSize.w, m_scSize.h, 20, 20, 20, 235 );
\tUI_DrawRectangle( m_scPos, m_scSize, uiInputFgColor );'''
new = 'UI_DrawSteamWindow( m_scPos.x, m_scPos.y, m_scSize.w, m_scSize.h, "Counter-Strike" );'
for f in ("controls/MessageBox.cpp", "controls/YesNoMessageBox.cpp"):
    s = load(f)
    if "UI_DrawSteamWindow" not in s:
        save(f, once(s, old, new))
