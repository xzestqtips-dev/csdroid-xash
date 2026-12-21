# Steam CS 1.6 in-game screens: team / class / buy menus, scoreboard, loading box.
# Positions come from resource/UI/*.res (640x480 layout), colours from ClientScheme.res.
M = "cs16-client/3rdparty/mainui_cpp/"


def edit(path, mark, pairs):
    s = open(path).read()
    if mark in s:
        return
    for a, b in pairs:
        assert s.count(a) == 1, (path, a[:60])
        s = s.replace(a, b, 1)
    open(path, "w").write(s)


# --- team, class and buy menus share CClientWindow
p = M + "menus/client/ClientWindow.cpp"
s = open(p).read()
if "STEAM_HUD" not in s:
    a = s.index("\tsize.w = 1024 - 100;")
    b = s.index("\tBaseClass::VidInit();", a)
    s = s[:a] + '''	// Frame 76..552 x 0..448 in the 640x480 layout, times 1.6
	size.w = 896;
	size.h = 716;
	pos.x = ( ( ScreenWidth - uiStatic.scaleX * 1024 ) / 2 ) / uiStatic.scaleX + 64;
	pos.y = 26;

''' + s[b:]
    s = s.replace("iTitleHeight = 96 * uiStatic.scaleY;", "iTitleHeight = 104 * uiStatic.scaleY;")

    a = s.index("void CClientWindow::Draw()")
    b = s.index("\tUI_DrawPic( m_scPos + roundCornerSize, roundCornerSize * 4,", a)
    head = s[a:b].replace("uiColorBlack", "STEAM_HUD_BG")
    s = s[:a] + "#define STEAM_HUD_BG     0xC4000000\n#define STEAM_HUD_TEXT   0xFFFFB000\n#define STEAM_HUD_LINE   0x80BC7000\n\n" + head + s[b:]
    s = s.replace("PackAlpha( uiPromptTextColor, 255 )", "STEAM_HUD_TEXT")

    a = "\tBaseClass::Draw();\n}\n\nbool CClientWindow::KeyDown"
    assert s.count(a) == 1
    s = s.replace(a, "\tUI_FillRect( m_scPos + Size( roundCornerSize.w, iTitleHeight - iGap ), Size( m_scSize.w - roundCornerSize.w * 2, iGap / 2 > 0 ? iGap / 2 : 1 ), STEAM_HUD_LINE );\n\n" + a)

    a = "\tact->pos = pos;\n"
    assert s.count(a) == 1
    s = s.replace(a, '''	// Steam: x 76, first row y 116, 32 apart, 148x20; Cancel at y 380
	if( pos.x == 100 )
	{
		pos.x = 58;
		pos.y = key == '0' ? 582 : 160 + ( pos.y - 180 ) * 51 / 50;
	}
	act->pos = pos;
''')
    for a, b in (("act->size = Size( 250, 32 );", "act->size = Size( 237, 32 );\n\tact->colorBase = STEAM_HUD_TEXT;"),
                 ("act->colorStroke = uiInputTextColor;", "act->colorStroke = STEAM_HUD_LINE;")):
        assert s.count(a) == 1, a
        s = s.replace(a, b)
    open(p, "w").write(s)

# --- scoreboard: 520x340 at c-260, 48
edit("cs16-client/cl_dll/hud/scoreboard.cpp", "Steam ClientScoreBoard", [
    ('''		xstart     = 0.125f * ScreenWidth;
		xend       = ScreenWidth - xstart;
		ystart     = 90;
		yend       = ScreenHeight - ystart;''', '''		// Steam ClientScoreBoard: 520x340 at c-260, 48
		float k    = ScreenHeight / 480.0f;
		xstart     = ScreenWidth * 0.5f - 260 * k;
		xend       = ScreenWidth * 0.5f + 260 * k;
		ystart     = 48 * k;
		yend       = ystart + 340 * k;'''),
    ("m_colors.a = 153;", "m_colors.a = 196;"),
])

# --- loading: a small titled box with a progress bar and Cancel
p = M + "menus/ConnectionProgress.cpp"
s = open(p).read()
if "Steam loading box" not in s:
    a = s.index("\tint dlg_h = ( m_iState == STATE_DOWNLOAD )?256:192;")
    b = s.index("bool CMenuConnectionProgress::DrawAnimation()")
    s = s[:a] + '''	// Steam loading box
	int dlg_w = 520;
	int dlg_h = ( m_iState == STATE_DOWNLOAD ) ? 240 : 170;

	SetRect(( uiStatic.width - dlg_w ) / 2, ( 768 - dlg_h ) / 2, dlg_w, dlg_h );
	pos.x += uiStatic.xOffset;
	pos.y += uiStatic.yOffset;

	title.Hide(); // the window has its own title bar
	background.Hide();
	consoleButton.Hide();

	commonText.SetCharSize( QM_SMALLFONT );
	commonText.SetRect( 20, 40, 480, 40 );
	commonProgress.SetRect( 20, 84, 480, 20 );
	disconnectButton.SetRect( dlg_w - 140, dlg_h - 48, 120, 32 );
	disconnectButton.SetCharSize( QM_SMALLFONT );
	disconnectButton.szName = "Cancel";

	if( m_iState == STATE_DOWNLOAD )
	{
		downloadText.Show();
		downloadText.SetCharSize( QM_SMALLFONT );
		downloadText.SetRect( 20, 112, 480, 40 );
		downloadProgress.Show();
		downloadProgress.SetRect( 20, 156, 480, 20 );
		skipButton.Show();
		skipButton.SetRect( 20, dlg_h - 48, 120, 32 );
	}
	else
	{
		downloadProgress.Hide();
		skipButton.Hide();
		downloadText.Hide();
	}

	CalcPosition();
	CalcSizes();
}

''' + s[b:]
    a = "0x40000000 );\n\tCMenuBaseWindow::Draw();"
    assert s.count(a) == 1
    s = s.replace(a, '0x40000000 );\n\tUI_DrawSteamWindow( m_scPos.x, m_scPos.y, m_scSize.w, m_scSize.h, "Loading..." );\n\tCMenuBaseWindow::Draw();')
    open(p, "w").write(s)
