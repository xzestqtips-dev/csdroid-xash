# Touch buttons in their own pass at the device's NATIVE resolution.
# Run after the stretch-resolution step of patch.sh AND after steam_stretch.py.
#
# With a custom resolution the touch layer used to be drawn into the small screen
# target, so the buttons were blown up with the picture (blocky, and sized by the
# chosen resolution). Now, when the render size differs from the real window, the
# normal in-picture pass skips the touch layer. After the screen target has been
# presented to the window (and before the buffer swap) the GL renderer switches to
# the window framebuffer at the real window size and asks the engine to draw the
# touch layer there. So the buttons:
#   - are sharp and the same size at any chosen resolution,
#   - can sit on the black borders when csd_stretch is 0 (the picture is letterboxed),
#   - are hit-tested in window space (menus, VGUI, console and the client DLL still
#     get coordinates mapped into the picture, as steam_stretch.py does).
#
# Fallbacks: the renderer sets refState.csd_touch_overlay every frame, and only
# when it can really draw the overlay (GL, render targets active, window size !=
# render size). Any other renderer or a failed render target leaves it 0, and the
# touch layer is drawn inside the picture exactly as before.
E = "xash3d-fwgs/"


def rd(p):
    return open(E + p).read()


def wr(p, s):
    open(E + p, "w").write(s)


# ---- ref API: touch callback for the renderer + per-frame flag from the renderer ----
s = rd("engine/ref_api.h")
if "CSD_DrawTouchNative" not in s:
    a = "\tstruct mspriteframe_s *(*R_GetSpriteFrame)( const struct model_s *pModel, int frame, float yaw );\n} ref_api_t;"
    assert s.count(a) == 1
    s = s.replace(a, "\tstruct mspriteframe_s *(*R_GetSpriteFrame)( const struct model_s *pModel, int frame, float yaw );\n\n\t// CS-Droid: draw the touch buttons for a window of width x height pixels\n\tvoid (*CSD_DrawTouchNative)( int width, int height );\n} ref_api_t;")
    a = "\tfloat scale_x;\n\tfloat scale_y;\n} ref_globals_t;"
    assert s.count(a) == 1
    s = s.replace(a, "\tfloat scale_x;\n\tfloat scale_y;\n\n\t// CS-Droid: set by the renderer every frame when it draws the touch layer itself,\n\t// at window size, after the picture is presented\n\tqboolean csd_touch_overlay;\n} ref_globals_t;")
    wr("engine/ref_api.h", s)

s = rd("engine/client/dll_int/ref_common.c")
if "Touch_DrawNative" not in s:
    a = "\tR_GetWindowHandle,\n\tR_GetSpriteFrame,\n};"
    assert s.count(a) == 1
    s = s.replace(a, "\tR_GetWindowHandle,\n\tR_GetSpriteFrame,\n\n\tTouch_DrawNative,\n};")
    a = '#include "client.h"\n'
    assert s.count(a) == 1
    s = s.replace(a, a + '#include "input.h" // Touch_DrawNative\n')
    wr("engine/client/dll_int/ref_common.c", s)

s = rd("engine/client/input.h")
if "Touch_DrawNative" not in s:
    a = "static inline void Touch_Draw( qboolean in_menu ) { }\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "static inline void Touch_DrawNative( int width, int height ) { }\n")
    a = "void Touch_Draw( qboolean in_menu );\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "void Touch_DrawNative( int width, int height );\n")
    wr("engine/client/input.h", s)

# ---- engine: native pass, skip in-picture pass, window-space hit-testing ----
s = rd("engine/client/input/in_touch.c")
if "Touch_DrawNative" not in s:
    # 1. the pass itself, and the gate in Touch_Draw
    a = "void Touch_Draw( qboolean in_menu )\n{\n\tif( !touch.initialized || ( !touch_enable.value && !touch.clientonly ))\n\t\treturn;\n"
    assert s.count(a) == 1
    s = s.replace(a, """// called by the renderer after the screen target was presented to the window
void Touch_DrawNative( int width, int height )
{
\tint ow = refState.width, oh = refState.height;

\tif( width <= 0 || height <= 0 || ow <= 0 )
\t\treturn;

\tcsd_touch_scale = (float)width / ow;
\trefState.width = width;
\trefState.height = height;
\tcsd_touch_native_pass = true;
\tTouch_Draw( false );
\tTouch_Draw( true );
\tcsd_touch_native_pass = false;
\trefState.width = ow;
\trefState.height = oh;
\tcsd_touch_scale = 1.0f;
\tTouch_UpdateViewport(); // back to the engine's render size for input handling
}

""" + a + "\n\t// the renderer draws the layer later, at window size (Touch_DrawNative)\n\tif( refState.csd_touch_overlay && !csd_touch_native_pass )\n\t\treturn;\n")

    a = "static void Touch_DrawTexture( float x1, float y1, float x2, float y2, int texture, byte *color )\n"
    assert s.count(a) == 1
    s = s.replace(a, """// CS-Droid: true while the touch layer is drawn at the real window size
static qboolean csd_touch_native_pass;
// window width / render width: pixel-sized things (stroke) keep the look they had in the picture
static float csd_touch_scale = 1.0f;

""" + a)

    # 2. stroke width is in pixels of the render size: scale it for the window
    for old, new in [
        ("touch.swidth / (float)refState.width + b->x1", "touch.swidth * csd_touch_scale / (float)refState.width + b->x1"),
        ("touch.swidth / (float)refState.height + b->y1", "touch.swidth * csd_touch_scale / (float)refState.height + b->y1"),
        ("const float swidth = touch.swidth;", "const float swidth = touch.swidth * csd_touch_scale;"),
    ]:
        assert s.count(old) == 1, old
        s = s.replace(old, new)

    # 3. edit-mode text: the console font is sized for the render size, so in the
    #    window pass use the touch font, which is sized in screen fractions
    a = "\t\t\tCon_DrawString( TO_SCRN_X( b->x1 ), TO_SCRN_Y( b->y1 ), b->name, color );\n"
    assert s.count(a) == 1
    s = s.replace(a, "\t\t\tif( csd_touch_native_pass )\n\t\t\t\tTouch_DrawText( b->x1, b->y1, 0, 1, b->name, color, 0.6f );\n\t\t\telse\n\t" + a)
    a = "\t\t\tCon_DrawString( TO_SCRN_X( 0 ), TO_SCRN_Y( GRID_Y * 11 ), text, color );\n"
    assert s.count(a) == 1
    s = s.replace(a, "\t\t\tif( csd_touch_native_pass )\n\t\t\t\tTouch_DrawText( 0, GRID_Y * 11, 0, 1, text, color, 0.5f );\n\t\t\telse\n\t" + a)

    # 4. hit-testing: buttons live in window space, keep the raw finger position for them
    a = "\n\t// CS-Droid: with csd_stretch 0 the picture is centred with black borders;"
    assert s.count(a) == 1, "run steam_stretch.py first"
    s = s.replace(a, "\n\tconst float csd_rx = x, csd_ry = y; // window space, before the picture mapping below" + a)
    a = "\tx = ( x * refState.width - touch.view_x ) / touch.view_width;\n\ty = ( y * refState.height - touch.view_y ) / SCRN_HEIGHT( 1 );\n"
    assert s.count(a) == 1
    s = s.replace(a, "\t// the touch layer is drawn over the whole window: hit-test it in window space\n\tif( refState.csd_touch_overlay )\n\t{\n\t\tx = csd_rx;\n\t\ty = csd_ry;\n\t}\n\n" + a)
    wr("engine/client/input/in_touch.c", s)

# ---- GL renderer ----
s = rd("ref/gl/gl_local.h")
if "GL_DrawNativeOverlay" not in s:
    a = "void GL_PresentScreenTarget( void );\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "void GL_DrawNativeOverlay( void );\nqboolean GL_NativeOverlayActive( void );\n")
    a = "static inline void GL_PresentScreenTarget( void ) { }\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "static inline void GL_DrawNativeOverlay( void ) { }\nstatic inline qboolean GL_NativeOverlayActive( void ) { return false; }\n")
    wr("ref/gl/gl_local.h", s)

s = rd("ref/gl/gl_rmain.c")
if "GL_DrawNativeOverlay" not in s:
    a = "void R_EndFrame( void )\n{\n\tGL_PresentScreenTarget();\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "\tGL_DrawNativeOverlay();\n")
    a = "\tGL_CheckRenderTargets();\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "\tgpGlobals->csd_touch_overlay = GL_NativeOverlayActive();\n")
    wr("ref/gl/gl_rmain.c", s)

s = rd("ref/gl/gl_fbo.c")
if "csd_native_overlay" not in s:
    assert "csd_stretch" in s, "run steam_stretch.py first"
    a = "void GL_BindScreenTarget( void )\n{\n\tconst gl_rendertarget_t *screen = &tr.targets.screen;\n\n\tif( !GL_RenderTargetsActive( ))\n\t\treturn;\n"
    assert s.count(a) == 1
    s = s.replace(a, a + "\n\t// CS-Droid: the native overlay pass draws straight into the window\n\tif( csd_native_overlay )\n\t{\n\t\tpglBindFramebuffer( GL_FRAMEBUFFER, 0 );\n\t\treturn;\n\t}\n")
    a = "/*\n================\nGL_BindScreenTarget\n"
    assert s.count(a) == 1
    s = s.replace(a, "// CS-Droid: set while the overlay is drawn into the window framebuffer\nstatic qboolean csd_native_overlay;\n\n" + a)
    a = "#endif // !XASH_GLES || !XASH_GL_STATIC"
    assert s.count(a) == 1
    s = s.replace(a, """/*
================
GL_NativeOverlayActive

true when the picture is scaled to the window, so the touch layer can be drawn
over the window afterwards (see GL_DrawNativeOverlay)
================
*/
qboolean GL_NativeOverlayActive( void )
{
\tint dx, dy, dw, dh;

\treturn GL_RenderTargetsActive() && gEngfuncs.CSD_DrawTouchNative && CSD_GetStretch( &dx, &dy, &dw, &dh );
}

/*
================
GL_DrawNativeOverlay

draws the engine's touch layer into the window at the real window size, on top of
the presented picture (and its black borders), so it does not depend on the
chosen resolution
================
*/
void GL_DrawNativeOverlay( void )
{
\tint ww, wh, ow, oh;

\tif( !GL_NativeOverlayActive( ))
\t\treturn;

\tww = (int)gEngfuncs.pfnGetCvarFloat( "width" );
\twh = (int)gEngfuncs.pfnGetCvarFloat( "height" );

\tif( tr.rotation & 1 )
\t{
\t\tint t = ww;
\t\tww = wh;
\t\twh = t;
\t}

\tow = gpGlobals->width;
\toh = gpGlobals->height;
\tgpGlobals->width = ww;
\tgpGlobals->height = wh;

\tcsd_native_overlay = true;
\tglState.in2DMode = false; // force a fresh 2D setup (viewport/projection) for the window
\tR_Set2DMode( true );
\tgEngfuncs.CSD_DrawTouchNative( ww, wh );
\tcsd_native_overlay = false;

\tgpGlobals->width = ow;
\tgpGlobals->height = oh;
}

""" + a)
    wr("ref/gl/gl_fbo.c", s)
