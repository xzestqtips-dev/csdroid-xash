# Touch buttons as their own layer: drawn after the game picture is on the window,
# on a fixed 600-line grid (800x600 height, width follows the screen), so the
# game resolution no longer changes how they look.
E = "xash3d-fwgs/"

def edit(path, old, new):
    s = open(E + path, errors="surrogateescape").read()
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("touch-layer: anchor not found in %s: %r" % (path, old))
    open(E + path, "w", errors="surrogateescape").write(s.replace(old, new, 1))

edit("engine/ref_api.h", "} ref_api_t;", "\n\tvoid (*CSD_DrawTouchLayer)( void );\n} ref_api_t;")

edit("engine/client/dll_int/ref_common.c", "static const ref_api_t gEngfuncs =",
     "void CSD_DrawTouchLayer( void );\n\nstatic const ref_api_t gEngfuncs =")
edit("engine/client/dll_int/ref_common.c", "\tR_GetSpriteFrame,\n};",
     "\tR_GetSpriteFrame,\n\n\tCSD_DrawTouchLayer,\n};")

p = "engine/client/cl_view.c"
edit(p, """/*
==================
V_PostRender
""", """void Touch_ResetViewport( void );

// set once the renderer asks for the layer; a renderer that never does
// (software) keeps drawing the buttons inside the frame
static qboolean csd_has_layer;
static qboolean csd_layer_wanted;

void CSD_DrawTouchLayer( void )
{
	int w = refState.width, h = refState.height;

	csd_has_layer = true;
	if( !csd_layer_wanted || h <= 0 )
		return;
	csd_layer_wanted = false;

	// same grid at every resolution
	refState.width = w * 600 / h;
	refState.height = 600;
	Touch_Draw( false );
	Touch_Draw( true );
	refState.width = w;
	refState.height = h;
	Touch_ResetViewport(); // taps are still handled at the game's size
}

/*
==================
V_PostRender
""")
edit(p, "\t\tTouch_Draw( false );\n\t\tSCR_RSpeeds();", "\t\tif( !csd_has_layer )\n\t\t\tTouch_Draw( false );\n\t\tSCR_RSpeeds();")
edit(p, "\t\tTouch_Draw( true );\n\t\tCon_DrawVersion();", "\t\tif( !csd_has_layer )\n\t\t\tTouch_Draw( true );\n\t\tcsd_layer_wanted = csd_has_layer;\n\t\tCon_DrawVersion();")

p = "ref/gl/gl_rmain.c"
edit(p, "\tGL_PresentScreenTarget();\n", """	GL_PresentScreenTarget();

	// touch layer, straight onto the window
	{
		int ww = (int)gEngfuncs.pfnGetCvarFloat( "width" );
		int wh = (int)gEngfuncs.pfnGetCvarFloat( "height" );
		int x = 0, y = 0, w = ww, h = wh;
		int vw = gpGlobals->height > 0 ? gpGlobals->width * 600 / gpGlobals->height : 0;
		matrix4x4 ortho, identity;

		if( tr.rotation == REF_ROTATE_NONE && ww > 0 && wh > 0 && vw > 0 )
		{
			// keep the borders of csd_stretch 0, so taps still line up
			if( gEngfuncs.pfnGetCvarFloat( "csd_stretch" ) <= 0.0f )
			{
				float scale = Q_min( (float)ww / gpGlobals->width, (float)wh / gpGlobals->height );
				w = gpGlobals->width * scale;
				h = gpGlobals->height * scale;
				x = ( ww - w ) / 2;
				y = ( wh - h ) / 2;
			}

			// 2D state first: it may rebind the game's render target
			R_Set2DMode( true );
			if( GL_RenderTargetsActive( ))
				pglBindFramebuffer( GL_FRAMEBUFFER, 0 );

			Matrix4x4_CreateOrtho( ortho, 0, vw, 600, 0, -99999, 99999 );
			Matrix4x4_LoadIdentity( identity );
			pglViewport( x, y, w, h );
			pglMatrixMode( GL_PROJECTION );
			GL_LoadMatrix( ortho );
			pglMatrixMode( GL_MODELVIEW );
			GL_LoadMatrix( identity );

			gEngfuncs.CSD_DrawTouchLayer();
			R_Set2DMode( false );
		}
	}
""")
edit("engine/client/input/in_touch.c", "static void Touch_InitConfig( void )\n{",
     "void Touch_ResetViewport( void )\n{\n\tTouch_UpdateViewport();\n}\n\nstatic void Touch_InitConfig( void )\n{")
print("ok touch layer")
