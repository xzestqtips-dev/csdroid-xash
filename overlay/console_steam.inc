// ---- CS-Droid: Steam GameUI console window ----
// Layout numbers are measured from a 770x382 screenshot of the real window and scaled with
// the screen height (con_steamu). The window is flat with rounded corners; drag the title bar
// to move it and the corner grip to resize it.
static cl_font_t con_steamfont;
static float con_steamu = 1.0f;	// screen height / 382
static int con_steamk = 1;		// whole-number border thickness
static int con_stdfont;
static int con_steamtitle;
static int con_steamskin;
static int con_steam_rows = 1;

// window position and size in reference pixels (screen height = 382), so it keeps the
// reference proportions on every screen shape
static float cs_wx = 33.0f, cs_wy = 27.0f, cs_ww = 560.0f, cs_wh = 282.0f;
static int cs_drag;			// 0 none, 1 moving, 2 resizing
static int cs_dragx, cs_dragy;
static float cs_dragwx, cs_dragwy, cs_dragww, cs_dragwh;

#define CS_U( n ) Q_max( 1, (int)(( n ) * con_steamu + 0.5f ))

typedef struct
{
	wrect_t win, title, close, grip, hist, sbar, sup, sdown, strack, thumb, entry, submit;
} con_steam_t;

static con_steam_t cst;

static int Con_ButtonAt( int x, int y );

// Colors are the real ones from platform/resource/TrackerScheme.res.
static const byte cs_ControlBG[3]     = { 76, 88, 68 };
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

// the atlas is drawn at any size, so letters keep the same share of the screen as in the reference
static void Con_SteamLoadFont( const char *charset, convar_t *rendermode )
{
	const int cp = !Q_stricmp( charset, "cp1252" );
	const float scale = con_steamu;
	cl_font_t *f = &con_steamfont;

	CL_FreeFont( f );
	f->hFontTexture = ref.dllFuncs.GL_LoadTexture( cp ? "console_cp1252.png" : "console_cp1251.png", NULL, 0, TF_FONT );
	if( !f->hFontTexture )
		return;

	con_steamtitle = ref.dllFuncs.GL_LoadTexture( "console_title.png", NULL, 0, TF_FONT );
	con_steamskin = ref.dllFuncs.GL_LoadTexture( "console_skin.png", NULL, 0, TF_FONT );

	f->type = FONT_VARIABLE;
	f->valid = true;
	f->scale = scale;
	f->rendermode = rendermode;
	f->charHeight = (int)( CS_FONT_ROW * scale + 0.5f );

	for( int i = 0; i < 256; i++ )
	{
		int adv = cs_fontadv[cp][i];
		wrect_t *rc = &f->fontRc[i];

		rc->left = ( i % 16 ) * CS_FONT_CELL;
		rc->top = ( i / 16 ) * CS_FONT_CELL;
		rc->right = rc->left + ( adv ? adv + 3 : 0 ); // room for letters that lean over
		rc->bottom = rc->top + CS_FONT_ROW + 2;
		f->charWidths[i] = (int)( adv * scale + 0.5f );
	}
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

// ButtonDepressedBorder: dark left/top, bright right/bottom
static void CS_Inset( const wrect_t *rc, int u )
{
	int x = rc->left, y = rc->top, w = rc->right - x, h = rc->bottom - y;

	CS_Rect( x, y, u, h - u, cs_BorderDark, 255 );
	CS_Rect( x, y, w, u, cs_BorderDark, 255 );
	CS_Rect( x + w - u, y + u, u, h - u, cs_BorderBright, 255 );
	CS_Rect( x, y + h - u, w, u, cs_BorderBright, 255 );
}

static void CS_Text( int x, int y, const char *s, const byte *c )
{
	rgba_t col;

	memcpy( col, c, sizeof( col ));
	CL_DrawString( x, y, s, col, con.curFont, FONT_DRAW_NOCOLOR );
}

// draws a part of a texture, in texels, to a rectangle on screen
static void CS_Pic( int tex, float x, float y, float w, float h, float s, float t, float sw, float th, float tw, float tht )
{
	if( tex && w > 0 && h > 0 )
		ref.dllFuncs.R_DrawStretchPic( x, y, w, h, s / tw, t / tht, ( s + sw ) / tw, ( t + th ) / tht, tex );
}

// a piece cut from the reference screenshot. With a border, the corners keep their size and
// the single row and column in the middle are stretched
static void CS_Skin( int id, float x0, float y0, float x1, float y1, int shade, int alpha )
{
	const short *p = cs_skin[id];
	const float b = p[4] * con_steamu;

	ref.dllFuncs.GL_SetRenderMode( kRenderTransTexture );
	ref.dllFuncs.Color4ub( shade, shade, shade, alpha );

	if( !p[4] )
	{
		CS_Pic( con_steamskin, x0, y0, x1 - x0, y1 - y0, p[0], p[1], p[2], p[3], 256, 256 );
		return;
	}

	const float dx[4] = { x0, x0 + b, x1 - b, x1 }, dy[4] = { y0, y0 + b, y1 - b, y1 };
	const float sx[3] = { 0, p[4] + 0.5f, p[2] - p[4] }, sy[3] = { 0, p[4] + 0.5f, p[3] - p[4] };

	for( int j = 0; j < 3; j++ )
	{
		for( int i = 0; i < 3; i++ )
		{
			CS_Pic( con_steamskin, dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j],
				p[0] + sx[i], p[1] + sy[j], i == 1 ? 0 : p[4], j == 1 ? 0 : p[4], 256, 256 );
		}
	}
}

static void CS_SkinRect( int id, const wrect_t *rc, int shade )
{
	CS_Skin( id, rc->left, rc->top, rc->right, rc->bottom, shade, 255 );
}

// "Console" is a picture one size up from the text
static void CS_Title( float x, float y )
{
	ref.dllFuncs.GL_SetRenderMode( kRenderTransTexture );
	ref.dllFuncs.Color4ub( cs_BrightText[0], cs_BrightText[1], cs_BrightText[2], 255 );
	CS_Pic( con_steamtitle, x - con_steamu, y - con_steamu, ( CS_TITLE_W ) * con_steamu, ( CS_TITLE_H ) * con_steamu,
		0, 0, CS_TITLE_W, CS_TITLE_H, 64, 16 );
}

static qboolean CS_Pressed( const wrect_t *rc )
{
	return Key_IsDown( K_MOUSE1 ) && CS_In( rc, con.mouse_x, con.mouse_y );
}

// reference pixels to screen pixels
static int CS_P( float n )
{
	return (int)( n * con_steamu + 0.5f );
}

// a rectangle given in reference pixels from the point x, y
static void CS_Ref( int x, int y, float l, float t, float w, float h, const byte *c )
{
	CS_Rect( x + CS_P( l ), y + CS_P( t ), Q_max( 1, CS_P( l + w ) - CS_P( l )), Q_max( 1, CS_P( t + h ) - CS_P( t )), c, 255 );
}

static void Con_SteamClampWindow( void )
{
	const float sw = refState.width / con_steamu, sh = refState.height / con_steamu;

	cs_ww = bound( 200.0f, cs_ww, sw );
	cs_wh = bound( 120.0f, cs_wh, sh );
	cs_wx = bound( 0.0f, cs_wx, sw - cs_ww );
	cs_wy = bound( 0.0f, cs_wy, sh - cs_wh );
}

static void Con_SteamLayout( const wrect_t *scr )
{
	const int k = CS_U( 1 ), sbw = CS_U( 16 );	// scroll buttons
	int x, y, w, h;

	Con_SteamClampWindow( );
	x = scr->left + CS_P( cs_wx );
	y = scr->top + CS_P( cs_wy );
	w = CS_P( cs_ww );
	h = CS_P( cs_wh );

	CS_SetRect( &cst.win, x, y, x + w, y + h );
	CS_SetRect( &cst.title, x, y, x + w, y + CS_P( 25 ));
	CS_SetRect( &cst.close, x + w - CS_P( 27 ), y + CS_P( 2 ), x + w - CS_P( 7 ), y + CS_P( 22 ));
	CS_SetRect( &cst.grip, x + w - CS_P( 16 ), y + h - CS_P( 12 ), x + w, y + h );

	CS_SetRect( &cst.hist, x + CS_P( 8 ), y + CS_P( 25 ), x + w - CS_P( 8 ), y + h - CS_P( 27 ));
	CS_SetRect( &cst.entry, x + CS_P( 8 ), y + h - CS_P( 23 ), x + w - CS_P( 80 ), y + h - CS_P( 5 ));
	CS_SetRect( &cst.submit, x + w - CS_P( 72 ), cst.entry.top, x + w - CS_P( 8 ), cst.entry.bottom );

	CS_SetRect( &cst.sbar, cst.hist.right - CS_U( 18 ), cst.hist.top, cst.hist.right - CS_U( 2 ), cst.hist.bottom - k );
	CS_SetRect( &cst.sup, cst.sbar.left, cst.sbar.top, cst.sbar.right, cst.sbar.top + CS_U( 17 ));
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

	CS_SetRect( rc, cst.hist.left + CS_U( 2 ) - space, cst.hist.top - ch,
		cst.sbar.left, cst.hist.bottom - CS_U( 2 ) + ch * 2 );
}

static void Con_SteamDrawFrame( void )
{
	const float u = con_steamu;
	const wrect_t *w = &cst.win;
	const int press = CS_Pressed( &cst.submit ) ? CS_U( 1 ) : 0;
	int a = (int)( bound( 0.2f, con_steamalpha.value, 1.0f ) * 255 );

	CS_Skin( CS_SKIN_WINDOW, w->left - u, w->top - u, w->right + u, w->bottom + u, 255, a );
	CS_Title( w->left + 15 * u, w->top + 9 * u );
	CS_Skin( CS_SKIN_CLOSE, w->right - 23 * u, w->top + 6 * u, w->right - 10 * u, w->top + 18 * u, 255, 255 );

	CS_SkinRect( CS_SKIN_PANE, &cst.hist, 255 );
	CS_SkinRect( CS_SKIN_ENTRY, &cst.entry, 255 );
	CS_SkinRect( CS_SKIN_SUBMIT, &cst.submit, press ? 200 : 255 );
	CS_Text( cst.submit.left + CS_U( 4 ) + press, cst.submit.top + CS_U( 2 ) + press, "Submit", cs_BaseText );

	CS_Skin( CS_SKIN_GRIP, w->right - 17 * u, w->bottom - 11 * u, w->right - 3 * u, w->bottom, 255, 255 );
}

static void Con_SteamDrawScrollbar( void )
{
	CS_SkinRect( CS_SKIN_TRACK, &cst.sbar, 255 );
	CS_SkinRect( CS_SKIN_UP, &cst.sup, 255 );
	CS_SkinRect( CS_SKIN_DOWN, &cst.sdown, 255 );

	if( cst.thumb.bottom > cst.thumb.top )
		CS_SkinRect( CS_SKIN_SUBMIT, &cst.thumb, 255 );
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

// press on the title bar or the grip starts moving / resizing the window
static qboolean Con_SteamDragStart( int x, int y )
{
	if( CS_In( &cst.grip, x, y )) cs_drag = 2;
	else if( CS_In( &cst.title, x, y ) && !CS_In( &cst.close, x, y ) && Con_ButtonAt( x, y ) < 0 ) cs_drag = 1;
	else return false;

	cs_dragx = x;
	cs_dragy = y;
	cs_dragwx = cs_wx;
	cs_dragwy = cs_wy;
	cs_dragww = cs_ww;
	cs_dragwh = cs_wh;
	return true;
}

static void Con_SteamDragMove( int x, int y )
{
	float dx = ( x - cs_dragx ) / con_steamu;
	float dy = ( y - cs_dragy ) / con_steamu;

	if( cs_drag == 1 )
	{
		cs_wx = cs_dragwx + dx;
		cs_wy = cs_dragwy + dy;
	}
	else
	{
		cs_ww = cs_dragww + dx;
		cs_wh = cs_dragwh + dy;
	}

	Con_SteamClampWindow( );
}
