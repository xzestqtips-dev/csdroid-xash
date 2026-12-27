// ---- CS-Droid: Steam GameUI console window ----
// Colors and borders are the real ones from platform/resource/TrackerScheme.res.
// Layout numbers (8 inset, 24 entry, 64 submit, ...) follow the GameUI console panel.
static cl_font_t con_steamfont;
static int con_steamk = 1;	// whole-number UI scale, also the scale of the Tahoma font
static int con_stdfont;
static int con_steam_rows = 1;

typedef struct
{
	wrect_t win, title, close, hist, sbar, sup, sdown, strack, thumb, entry, submit;
} con_steam_t;

static con_steam_t cst;

static const byte cs_ControlBG[3]     = { 76, 88, 68 };
static const byte cs_ControlDarkBG[3] = { 90, 106, 80 };
static const byte cs_WindowBG[3]      = { 62, 70, 55 };
static const byte cs_SelectionBG[3]   = { 149, 136, 49 };
static const byte cs_BorderBright[3]  = { 136, 145, 128 };
static const byte cs_BorderDark[3]    = { 40, 46, 34 };
static const byte cs_BorderSel[3]     = { 0, 0, 0 };
static const rgba_t cs_BaseText       = { 216, 222, 211, 255 };
static const rgba_t cs_BrightText     = { 255, 255, 255, 255 };
static const rgba_t cs_DimText        = { 160, 170, 149, 255 };
static const rgba_t cs_DisabledText   = { 117, 128, 111, 255 };

static qboolean Con_SteamOn( void )
{
	return con_steam.value && con_steamfont.valid && refState.width > 0;
}

static void Con_PickFont( void )
{
	if( con_steam.value && con_steamfont.valid )
		con.curFont = &con_steamfont;
	else con.curFont = &con.chars[con_stdfont];
}

static qboolean CS_In( const wrect_t *rc, int x, int y )
{
	return x >= rc->left && x < rc->right && y >= rc->top && y < rc->bottom;
}

static void CS_SetRect( wrect_t *rc, int l, int t, int r, int b )
{
	rc->left = l;
	rc->top = t;
	rc->right = r;
	rc->bottom = b;
}

static void CS_Rect( int x, int y, int w, int h, const byte *c, int a )
{
	if( w > 0 && h > 0 )
		ref.dllFuncs.FillRGBA( kRenderTransTexture, x, y, w, h, c[0], c[1], c[2], a );
}

static void CS_Box( const wrect_t *rc, const byte *c, int a )
{
	CS_Rect( rc->left, rc->top, rc->right - rc->left, rc->bottom - rc->top, c, a );
}

// RaisedBorder: bright left/top, dark right/bottom
static void CS_Raised( const wrect_t *rc, int u )
{
	int x = rc->left, y = rc->top, w = rc->right - x, h = rc->bottom - y;

	CS_Rect( x, y, u, h - u, cs_BorderBright, 255 );
	CS_Rect( x, y, w - u, u, cs_BorderBright, 255 );
	CS_Rect( x + w - u, y, u, h, cs_BorderDark, 255 );
	CS_Rect( x, y + h - u, w, u, cs_BorderDark, 255 );
}

// InsetBorder / ButtonDepressedBorder: dark left/top, bright right/bottom
static void CS_Inset( const wrect_t *rc, int u )
{
	int x = rc->left, y = rc->top, w = rc->right - x, h = rc->bottom - y;

	CS_Rect( x, y, u, h - u, cs_BorderDark, 255 );
	CS_Rect( x, y, w, u, cs_BorderDark, 255 );
	CS_Rect( x + w - u, y + u, u, h - u, cs_BorderBright, 255 );
	CS_Rect( x, y + h - u, w, u, cs_BorderBright, 255 );
}

// ButtonKeyFocusBorder, used by the default button: black outline with a raised bevel inside
static void CS_KeyFocus( const wrect_t *rc, int u )
{
	int x = rc->left, y = rc->top, w = rc->right - x, h = rc->bottom - y;

	CS_Rect( x, y, u, h, cs_BorderSel, 255 );
	CS_Rect( x + u, y, u, h - u, cs_BorderBright, 255 );
	CS_Rect( x, y, w, u, cs_BorderSel, 255 );
	CS_Rect( x + u, y + u, w - u, u, cs_BorderBright, 255 );
	CS_Rect( x + w - u, y, u, h, cs_BorderSel, 255 );
	CS_Rect( x + w - 2 * u, y + u, u, h - u, cs_BorderDark, 255 );
	CS_Rect( x, y + h - u, w, u, cs_BorderSel, 255 );
	CS_Rect( x + u, y + h - 2 * u, w - 2 * u, u, cs_BorderDark, 255 );
}

static void CS_Text( int x, int y, const char *s, const byte *c )
{
	rgba_t col;

	memcpy( col, c, sizeof( col ));
	CL_DrawString( x, y, s, col, con.curFont, FONT_DRAW_NOCOLOR );
}

static qboolean CS_Pressed( const wrect_t *rc )
{
	return Key_IsDown( K_MOUSE1 ) && CS_In( rc, con.mouse_x, con.mouse_y );
}

static void Con_SteamLayout( const wrect_t *scr )
{
	const int k = con_steamk;
	const int sw = scr->right - scr->left, sh = scr->bottom - scr->top;
	const int w = Q_min( 460 * k, sw - 8 * k );
	const int h = Q_min( 300 * k, sh * 84 / 100 );
	const int x = scr->left + ( sw - w ) / 2;
	const int y = scr->top + Q_max( 4 * k, sh / 50 );
	const int titleH = 23 * k, inset = 8 * k, topH = 4 * k, entryInset = 4 * k;
	const int entryH = 24 * k, submitW = 64 * k, submitInset = 7 * k, frameInset = 5 * k;
	const int btn = 18 * k, sbw = 17 * k;
	int pl = x + frameInset, pt = y + titleH, pw = w - frameInset * 2, ph = h - titleH - frameInset;
	int ey;

	CS_SetRect( &cst.win, x, y, x + w, y + h );
	CS_SetRect( &cst.title, x + k, y + k, x + w - k, y + titleH );
	CS_SetRect( &cst.close, x + w - 6 * k - btn, y + ( titleH - btn ) / 2, x + w - 6 * k, y + ( titleH - btn ) / 2 + btn );

	CS_SetRect( &cst.hist, pl + inset, pt + inset + topH, pl + pw - inset,
		pt + inset + topH + ph - ( entryInset * 2 + inset * 2 + topH + entryH ));

	ey = pt + ph - ( entryInset + inset + entryH );
	CS_SetRect( &cst.entry, pl + inset, ey, pl + pw - ( inset + submitW + submitInset ), ey + entryH );
	CS_SetRect( &cst.submit, pl + pw - ( inset + submitW ), ey, pl + pw - inset, ey + entryH );

	CS_SetRect( &cst.sbar, cst.hist.right - k - sbw, cst.hist.top + k, cst.hist.right - k, cst.hist.bottom - k );
	CS_SetRect( &cst.sup, cst.sbar.left, cst.sbar.top, cst.sbar.right, cst.sbar.top + sbw );
	CS_SetRect( &cst.sdown, cst.sbar.left, cst.sbar.bottom - sbw, cst.sbar.right, cst.sbar.bottom );
	CS_SetRect( &cst.strack, cst.sbar.left, cst.sup.bottom, cst.sbar.right, cst.sdown.top );

	// slider handle, only when there is something to scroll
	int total = CON_LINES_COUNT, trackH = cst.strack.bottom - cst.strack.top;
	int maxs = total - con_steam_rows;

	CS_SetRect( &cst.thumb, 0, 0, 0, 0 );
	if( maxs > 0 && trackH > 0 )
	{
		int th = Q_min( trackH, Q_max( sbw, trackH * con_steam_rows / total ));
		float t = 1.0f - bound( 0, con.backscroll, maxs ) / (float)maxs;
		int ty = cst.strack.top + (int)(( trackH - th ) * t );

		CS_SetRect( &cst.thumb, cst.strack.left, ty, cst.strack.right, ty + th );
	}
}

// where the history text goes. Same as the full-screen console unless the Steam window is on
static void Con_GetHistoryArea( int lines, wrect_t *rc )
{
	wrect_t scr;

	Con_GetSafeArea( lines, rc );

	if( !Con_SteamOn( ))
		return;

	Con_GetSafeArea( refState.height, &scr );
	Con_SteamLayout( &scr );

	// the text code puts the input line two rows above the bottom of this rectangle
	int ch = con.curFont->charHeight;
	int space = con.curFont->charWidths[' '];

	CS_SetRect( rc, cst.hist.left + 4 * con_steamk - space, cst.hist.top + con_steamk - ch,
		cst.sbar.left, cst.hist.bottom - con_steamk + ch * 2 );
}

static void Con_SteamDrawFrame( void )
{
	const int k = con_steamk;
	const int ch = con.curFont->charHeight;
	byte a = (byte)( bound( 0.2f, con_steamalpha.value, 1.0f ) * 255 );
	int tw = 0;

	CS_Box( &cst.win, cs_ControlBG, a );
	CS_Raised( &cst.win, k );

	CS_Text( cst.win.left + 8 * k, cst.win.top + ( 23 * k - ch ) / 2, "Console", cs_BrightText );

	// close button, a Marlett X in the title bar
	CS_Box( &cst.close, cs_ControlBG, 255 );
	if( CS_Pressed( &cst.close )) CS_Inset( &cst.close, k );
	else CS_Raised( &cst.close, k );

	int cx = ( cst.close.left + cst.close.right ) / 2 - 4 * k + ( CS_Pressed( &cst.close ) ? k : 0 );
	int cy = ( cst.close.top + cst.close.bottom ) / 2 - 4 * k + ( CS_Pressed( &cst.close ) ? k : 0 );

	for( int i = 0; i < 8; i++ )
	{
		CS_Rect( cx + i * k, cy + i * k, Q_min( 2, 8 - i ) * k, k, cs_BorderBright, 255 );
		CS_Rect( cx + ( 7 - i ) * k - ( i > 0 ? k : 0 ), cy + i * k, Q_min( 2, i + 1 ) * k, k, cs_BorderBright, 255 );
	}

	// output pane and text entry
	CS_Box( &cst.hist, cs_WindowBG, a );
	CS_Inset( &cst.hist, k );
	CS_Box( &cst.entry, cs_WindowBG, a );
	CS_Inset( &cst.entry, k );

	// submit: the default button, so it has the key focus border until it is pressed
	CS_Box( &cst.submit, cs_ControlBG, 255 );
	CL_DrawStringLen( con.curFont, "Submit", &tw, NULL, 0 );

	int press = CS_Pressed( &cst.submit ) ? k : 0;

	if( press ) CS_Inset( &cst.submit, k );
	else CS_KeyFocus( &cst.submit, k );

	CS_Text( ( cst.submit.left + cst.submit.right - tw ) / 2 + press,
		( cst.submit.top + cst.submit.bottom - ch ) / 2 + press, "Submit", cs_BaseText );
}

static void CS_Arrow( const wrect_t *rc, qboolean up )
{
	const int k = con_steamk;
	int cx = ( rc->left + rc->right ) / 2, cy = ( rc->top + rc->bottom ) / 2;

	for( int i = 0; i < 4; i++ )
	{
		int row = up ? i : 3 - i;

		CS_Rect( cx - i * k - ( k / 2 ), cy - 2 * k + row * k, ( 2 * i + 1 ) * k, k, cs_DimText, 255 );
	}
}

static void Con_SteamDrawScrollbar( void )
{
	const int k = con_steamk;

	CS_Box( &cst.sbar, cs_ControlDarkBG, 255 );

	CS_Box( &cst.sup, cs_ControlBG, 255 );
	CS_Raised( &cst.sup, k );
	CS_Arrow( &cst.sup, true );

	CS_Box( &cst.sdown, cs_ControlBG, 255 );
	CS_Raised( &cst.sdown, k );
	CS_Arrow( &cst.sdown, false );

	if( cst.thumb.bottom > cst.thumb.top )
	{
		CS_Box( &cst.thumb, cs_ControlBG, 255 );
		CS_Raised( &cst.thumb, k );
	}

	// the pane's own border sits over the edge of the bar
	CS_Inset( &cst.hist, k );
}

// returns true when the tap hit part of the scroll bar
static qboolean Con_SteamScrollClick( int x, int y )
{
	if( CS_In( &cst.sup, x, y ))
		Con_PageUp( 1 );
	else if( CS_In( &cst.sdown, x, y ))
		Con_PageDown( 1 );
	else if( CS_In( &cst.strack, x, y ))
	{
		int page = Q_max( 1, con_steam_rows - 1 );

		if( y < cst.thumb.top ) Con_PageUp( page );
		else if( y >= cst.thumb.bottom ) Con_PageDown( page );
	}
	else return false;

	return true;
}

