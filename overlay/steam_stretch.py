# "Stretch aspect" option. Run after the stretch-resolution step of patch.sh.
# csd_stretch 1 (default): the chosen resolution fills the whole window, as before.
# csd_stretch 0: it keeps its own aspect ratio, centred, with black borders.
# Touch input is remapped into the picture, so buttons, the menu cursor and
# looking around line up with what is drawn; a finger on a border counts as the
# nearest edge of the picture, so the edge buttons stay reachable.
E = "xash3d-fwgs/"

# ---- renderer: where the picture goes in the window, and clear the borders ----
p = E + "ref/gl/gl_fbo.c"
s = open(p).read()
if "csd_stretch" not in s:
    a = s.index("static qboolean CSD_GetStretch( int *dw, int *dh )")
    b = s.index("/*\n================\n", a)
    s = s[:a] + '''static qboolean CSD_GetStretch( int *dx, int *dy, int *dw, int *dh )
{
	int ww = (int)gEngfuncs.pfnGetCvarFloat( "width" );
	int wh = (int)gEngfuncs.pfnGetCvarFloat( "height" );
	int rw = gpGlobals->width, rh = gpGlobals->height;

	if( tr.rotation & 1 )
	{
		int t = ww;
		ww = wh;
		wh = t;
	}

	if( ww <= 0 || wh <= 0 || rw <= 0 || rh <= 0 )
		return false;

	if( ww == rw && wh == rh )
		return false;

	*dx = *dy = 0;
	*dw = ww;
	*dh = wh;

	// csd_stretch 0: keep the aspect ratio and centre it, the rest stays black
	if( gEngfuncs.pfnGetCvarFloat( "csd_stretch" ) <= 0.0f )
	{
		float scale = (float)ww / rw;

		if( (float)wh / rh < scale )
			scale = (float)wh / rh;

		*dw = (int)( rw * scale );
		*dh = (int)( rh * scale );
		*dx = ( ww - *dw ) / 2;
		*dy = ( wh - *dh ) / 2;
	}
	return true;
}

''' + s[b:]
    a = "\t\tint csd_dw, csd_dh;\n\t\tif( CSD_GetStretch( &csd_dw, &csd_dh ))"
    assert s.count(a) == 1
    s = s.replace(a, "\t\tint csd_dx, csd_dy, csd_dw, csd_dh;\n\t\tif( CSD_GetStretch( &csd_dx, &csd_dy, &csd_dw, &csd_dh ))")
    a = "\tif( CSD_GetStretch( &dw, &dh ))\n\t{\n\t\tdx = dy = 0;\n\t\tfilter = gl_fbo_nearest.value ? GL_NEAREST : GL_LINEAR;\n\t}\n"
    assert s.count(a) == 1
    s = s.replace(a, '''	if( CSD_GetStretch( &dx, &dy, &dw, &dh ))
	{
		filter = gl_fbo_nearest.value ? GL_NEAREST : GL_LINEAR;

		// black borders: wipe the window first, or old frames show in them
		if( dx > 0 || dy > 0 )
		{
			pglBindFramebuffer( GL_FRAMEBUFFER, 0 );
			pglDisable( GL_SCISSOR_TEST );
			pglClearColor( 0.0f, 0.0f, 0.0f, 1.0f );
			pglClear( GL_COLOR_BUFFER_BIT );
		}
	}
''')
    open(p, "w").write(s)

# ---- engine: the cvar, and touch remapping ----
p = E + "engine/client/input/in_touch.c"
s = open(p).read()
if "csd_stretch" not in s:
    a = "static CVAR_DEFINE( touch_emulate,"
    assert s.count(a) == 1
    s = s.replace(a, 'CVAR_DEFINE_AUTO( csd_stretch, "1", FCVAR_ARCHIVE, "stretch the picture over the whole screen; 0 keeps its aspect ratio with black borders" );\n' + a)
    a = "\tCvar_RegisterVariable( &touch_safearea );"
    assert s.count(a) == 1
    s = s.replace(a, a + "\n\tCvar_RegisterVariable( &csd_stretch );")
    a = "\n\tif( cls.key_dest == key_game && cls.state == ca_cinematic )\n\t{\n\t\tif( type == event_up )\n\t\t\tCL_Escape_f();"
    assert s.count(a) == 1
    s = s.replace(a, '''
	// CS-Droid: with csd_stretch 0 the picture is centred with black borders;
	// map the finger into the picture so every touch control lines up with it
	if( csd_stretch.value <= 0.0f )
	{
		float ww = Cvar_VariableValue( "width" ), wh = Cvar_VariableValue( "height" );
		float rw = refState.width, rh = refState.height;

		if( ref.rotation & 1 )
		{
			float t = ww;
			ww = wh;
			wh = t;
		}

		if( ww > 0 && wh > 0 && rw > 0 && rh > 0 && ( ww != rw || wh != rh ))
		{
			float scale = ww / rw, dw, dh;

			if( wh / rh < scale )
				scale = wh / rh;

			dw = rw * scale;
			dh = rh * scale;
			x = bound( 0.0f, ( x * ww - ( ww - dw ) * 0.5f ) / dw, 1.0f );
			y = bound( 0.0f, ( y * wh - ( wh - dh ) * 0.5f ) / dh, 1.0f );
			dx = dx * ww / dw;
			dy = dy * wh / dh;
		}
	}
''' + a)
    open(p, "w").write(s)
