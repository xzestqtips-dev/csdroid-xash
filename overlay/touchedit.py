# Easier touch layout editing + in-game gear tab (engine, in_touch.c):
#  - the whole screen is darkened while editing so the controls stand out
#  - a button's hitbox/name is only highlighted when you tap it (hidden buttons keep a grey box)
#  - one-finger resize: tap a button, then drag the green square at its bottom-right corner
#  - touches in the safe-area margin count as the nearest screen edge, so buttons at the edge can be grabbed
#  - a small gear tab on the top edge, middle of the screen (like PojavLauncher's): tap it to open the
#    editor while playing. It hides the default layout's own big settings button so there is one icon.
E = "xash3d-fwgs/"
p = E + "engine/client/input/in_touch.c"
s = open(p).read()


def rep(a, b):
    global s
    assert s.count(a) == 1, (a[:70], s.count(a))
    s = s.replace(a, b, 1)


if "csd_resize_by_handle" not in s:
    # flag shared by the editor functions
    rep("static void IN_TouchEditClear( void );\n",
        "static void IN_TouchEditClear( void );\nstatic qboolean csd_resize_by_handle = false;\n")

    # 1. dark screen while editing (the old fill was a 1x1 pixel, so nothing was darkened)
    rep("""	if( touch.state >= state_edit && touch_grid_enable.value )
	{
		if( touch_in_menu.value )
			ref.dllFuncs.FillRGBA( kRenderTransTexture, 0, 0, 1, 1, 32, 32, 32, 255 );
		else
			ref.dllFuncs.FillRGBA( kRenderTransTexture, 0, 0, 1, 1, 0, 0, 0, 112 );

""", """	if( touch.state >= state_edit )
	{
		if( touch_in_menu.value )
			ref.dllFuncs.FillRGBA( kRenderTransTexture, 0, 0, refState.width, refState.height, 32, 32, 32, 255 );
		else
			ref.dllFuncs.FillRGBA( kRenderTransTexture, 0, 0, refState.width, refState.height, 0, 0, 0, 190 );
	}

	if( touch.state >= state_edit && touch_grid_enable.value )
	{
""")

    # 2. hitbox + name only for the tapped button (hidden buttons stay visible as grey boxes)
    rep("""		if( touch.state >= state_edit && !FBitSet( b->flags, TOUCH_FL_NOEDIT ))
		{
			rgba_t color;

			if( !FBitSet( b->flags, TOUCH_FL_HIDE ))
				MakeRGBA( color, 255, 255, 0, 32 );""", """		if( touch.state >= state_edit && !FBitSet( b->flags, TOUCH_FL_NOEDIT )
			&& ( b == touch.edit || b == touch.selection || FBitSet( b->flags, TOUCH_FL_HIDE )))
		{
			rgba_t color;

			if( !FBitSet( b->flags, TOUCH_FL_HIDE ))
				MakeRGBA( color, 255, 255, 0, 64 );""")

    # 3a. draw the resize handle on the selected button
    rep("""			ref.dllFuncs.FillRGBA( kRenderTransTexture, TO_SCRN_X( b->x1 ), TO_SCRN_Y( b->y1 ),
				SCRN_WIDTH( b->x2 - b->x1 ), SCRN_HEIGHT( b->y2 - b->y1 ), 255, 0, 0, 64 );
""", """			ref.dllFuncs.FillRGBA( kRenderTransTexture, TO_SCRN_X( b->x1 ), TO_SCRN_Y( b->y1 ),
				SCRN_WIDTH( b->x2 - b->x1 ), SCRN_HEIGHT( b->y2 - b->y1 ), 255, 0, 0, 64 );

			// resize handle: drag it to change width and height with one finger
			ref.dllFuncs.FillRGBA( kRenderTransTexture, TO_SCRN_X( b->x2 - GRID_X * 1.5f ), TO_SCRN_Y( b->y2 - GRID_Y * 1.5f ),
				SCRN_WIDTH( GRID_X * 3.0f ), SCRN_HEIGHT( GRID_Y * 3.0f ), 0, 255, 0, 170 );
""")

    # 3b. start a handle resize
    rep("""		if( touch.showeditbuttons && Touch_ButtonPress( &touch.list_edit, type, fingerID, x, y ))
			return true;
	}
""", """		if( touch.showeditbuttons && Touch_ButtonPress( &touch.list_edit, type, fingerID, x, y ))
			return true;

		if( touch.selection && !FBitSet( touch.selection->flags, TOUCH_FL_NOEDIT ))
		{
			const touch_button_t *sel = touch.selection;
			float hx = GRID_X * 2.0f, hy = GRID_Y * 2.0f;

			if( x > sel->x2 - hx && x < sel->x2 + hx && y > sel->y2 - hy && y < sel->y2 + hy )
			{
				touch.edit = touch.selection;
				touch.edit->finger = fingerID;
				touch.selection = NULL;
				csd_resize_by_handle = true;
				touch.state = state_edit_move;
				return true;
			}
		}
	}
""")

    # 3c. the first finger resizes instead of moving when it grabbed the handle
    rep("""		else if( type == event_motion ) // shutdown button move
		{
			touch.edit->y1 += dy;
			touch.edit->y2 += dy;
			touch.edit->x1 += dx;
			touch.edit->x2 += dx;
		}
""", """		else if( type == event_motion ) // shutdown button move
		{
			if( csd_resize_by_handle )
			{
				touch.edit->x2 = Q_max( touch.edit->x2 + dx, touch.edit->x1 + GRID_X * 2.0f );
				touch.edit->y2 = Q_max( touch.edit->y2 + dy, touch.edit->y1 + GRID_Y * 2.0f );
			}
			else
			{
				touch.edit->y1 += dy;
				touch.edit->y2 += dy;
				touch.edit->x1 += dx;
				touch.edit->x2 += dx;
			}
		}
""")
    rep("""			touch_button_t *b = touch.edit;

			IN_TouchCheckCoords( &b->x1, &b->y1, &b->x2, &b->y2 );
			IN_TouchEditClear();
""", """			touch_button_t *b = touch.edit;

			IN_TouchCheckCoords( &b->x1, &b->y1, &b->x2, &b->y2 );
			IN_TouchEditClear();
			csd_resize_by_handle = false;
""")
    rep("""	touch.resize_finger = -1;
	touch.edit = NULL;
	touch.selection = NULL;
}
""", """	touch.resize_finger = -1;
	touch.edit = NULL;
	touch.selection = NULL;
	csd_resize_by_handle = false;
}
""")

    # 4. touches in the safe-area margin act on the nearest edge while editing
    rep("""	y = ( y * refState.height - touch.view_y ) / SCRN_HEIGHT( 1 );
	return Touch_ControlsEvent( type, fingerID, x, y, dx, dy );""", """	y = ( y * refState.height - touch.view_y ) / SCRN_HEIGHT( 1 );

	if( touch.state >= state_edit )
	{
		float ymax = touch.view_height / SCRN_HEIGHT( 1 );

		x = bound( 0.0005f, x, 0.9995f );
		y = bound( 0.0005f, y, ymax > 0.01f ? ymax - 0.0005f : 0.9995f );
	}

	return Touch_ControlsEvent( type, fingerID, x, y, dx, dy );""")

# ---- in-game gear tab ----
if "Touch_GearEvent" not in s:
    # drawing, placed right before Touch_Draw
    rep("void Touch_Draw( qboolean in_menu )\n{\n", r'''// CS-Droid gear tab: small tab on the top edge, middle of the screen. Tap = open the layout editor.
static int csd_gear_finger = -1;

static void Touch_GearRect( float *x1, float *y1, float *x2, float *y2 )
{
	*x1 = 0.5f - GRID_X * 1.75f;
	*x2 = 0.5f + GRID_X * 1.75f;
	*y1 = 0.0f;
	*y2 = GRID_Y * 2.2f;
}

static void Touch_DrawGear( void )
{
	// 9x9 gear, 1 = lit pixel
	static const char *gear[9] =
	{
		"000111000",
		"010111010",
		"001111100",
		"111101111",
		"111000111",
		"111101111",
		"001111100",
		"010111010",
		"000111000",
	};
	float x1, y1, x2, y2;
	float px, py, pw, ph;
	int unit, gx, gy;
	byte a = ( csd_gear_finger != -1 ) ? 235 : 150;

	if( touch.state != state_none || cls.key_dest != key_game || cls.state != ca_active )
		return;

	// the default layout has its own big settings button in the same place: hide it, the tab replaces it
	for( touch_button_t *b = touch.list_user.first; b; b = b->next )
		if( !Q_strcmp( b->command, "touch_enableedit" ))
			SetBits( b->flags, TOUCH_FL_HIDE );

	if( !touch_gear_tab.value )
		return;

	Touch_GearRect( &x1, &y1, &x2, &y2 );
	px = TO_SCRN_X( x1 );
	py = TO_SCRN_Y( y1 );
	pw = SCRN_WIDTH( x2 - x1 );
	ph = SCRN_HEIGHT( y2 - y1 );

	// tab body plus a thin light edge on the left, right and bottom
	ref.dllFuncs.FillRGBA( kRenderTransTexture, px, py, pw, ph, 0, 0, 0, a );
	ref.dllFuncs.FillRGBA( kRenderTransTexture, px, py, 1, ph, 255, 255, 255, 90 );
	ref.dllFuncs.FillRGBA( kRenderTransTexture, px + pw - 1, py, 1, ph, 255, 255, 255, 90 );
	ref.dllFuncs.FillRGBA( kRenderTransTexture, px, py + ph - 1, pw, 1, 255, 255, 255, 90 );

	unit = (int)( Q_min( ph * 0.7f, pw * 0.5f ) / 9.0f );
	if( unit < 2 )
		unit = 2;

	gx = (int)( px + ( pw - unit * 9 ) * 0.5f );
	gy = (int)( py + ( ph - unit * 9 ) * 0.5f );

	for( int j = 0; j < 9; j++ )
		for( int i = 0; i < 9; i++ )
			if( gear[j][i] == '1' )
				ref.dllFuncs.FillRGBA( kRenderTransTexture, gx + i * unit, gy + j * unit, unit, unit, 255, 255, 255, 235 );
}

void Touch_Draw( qboolean in_menu )
{
''')
    rep("\tTouch_DrawButtons( &touch.list_user );\n",
        "\tTouch_DrawButtons( &touch.list_user );\n\n\tif( !in_menu )\n\t\tTouch_DrawGear();\n")

    # input, placed right before Touch_ControlsEvent
    rep("static int Touch_ControlsEvent( touchEventType type, int fingerID, float x, float y, float dx, float dy )\n{\n", r'''static qboolean Touch_GearEvent( touchEventType type, int fingerID, float x, float y )
{
	float x1, y1, x2, y2, pad = GRID_X * 0.8f;
	qboolean inside;

	if( !touch_gear_tab.value || cls.key_dest != key_game || cls.state != ca_active )
		return false;

	Touch_GearRect( &x1, &y1, &x2, &y2 );
	inside = x > x1 - pad && x < x2 + pad && y < y2 + pad;

	if( type == event_down && inside && csd_gear_finger == -1 )
	{
		csd_gear_finger = fingerID;
		return true;
	}

	if( fingerID != csd_gear_finger )
		return false;

	if( type == event_up )
	{
		csd_gear_finger = -1;
		if( inside )
			Cbuf_AddText( "touch_enableedit\n" );
	}

	return true;
}

static int Touch_ControlsEvent( touchEventType type, int fingerID, float x, float y, float dx, float dy )
{
	if( touch.state == state_none && Touch_GearEvent( type, fingerID, x, y ))
		return true;

''')

if "touch_gear_tab );" not in s:
    rep("static CVAR_DEFINE_AUTO( touch_in_menu,", 'static CVAR_DEFINE_AUTO( touch_gear_tab, "0", FCVAR_ARCHIVE, "show the small gear tab at the top of the screen (opens the layout editor)" );\nstatic CVAR_DEFINE_AUTO( touch_in_menu,')
    rep("\tCvar_RegisterVariable( &touch_in_menu );\n", "\tCvar_RegisterVariable( &touch_in_menu );\n\tCvar_RegisterVariable( &touch_gear_tab );\n")

open(p, "w").write(s)
print("touch editor + gear tab patched")
