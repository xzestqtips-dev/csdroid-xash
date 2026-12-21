# Menu 3D player previews (class menu, player setup) erased the whole menu when a
# custom resolution was on: after drawing the model, the scene render target was
# copied over the screen target. Draw such world-less views straight into the
# screen target instead.
p = "xash3d-fwgs/ref/gl/gl_rmain.c"
s = open(p).read()
if "CS-Droid: menu model preview" not in s:
    a = "\t\tGL_BindSceneTarget();\n\t\tGL_GetSceneTargetSize( &scene_width, &scene_height );\n"
    assert s.count(a) == 1
    s = s.replace(a, a +
        "\n"
        "\t\t// CS-Droid: menu model preview - keep the menu that is already on screen\n"
        "\t\tif( !FBitSet( RI.rvp.flags, RF_DRAW_WORLD ) && GL_RenderTargetsActive( ))\n"
        "\t\t{\n"
        "\t\t\tglState.sceneTargetDrawn = false; // nothing to copy over\n"
        "\t\t\tGL_BindScreenTarget();\n"
        "\t\t\tscene_width = gpGlobals->width;\n"
        "\t\t\tscene_height = gpGlobals->height;\n"
        "\t\t}\n", 1)
    open(p, "w").write(s)
print("model preview ok")

# default_fov had no visible effect: the game code always sends 90 for
# "not zoomed", which overrode the cvar. Treat 90 as "use default_fov".
def edit(f, mark, a, b):
    p = "cs16-client/cl_dll/" + f
    s = open(p, newline="").read()
    if mark in s:
        return
    if "\r\n" in s:
        a, b = a.replace("\n", "\r\n"), b.replace("\n", "\r\n")
    assert s.count(a) == 1, (f, a)
    open(p, "w", newline="").write(s.replace(a, b, 1))

edit("hud_redraw.cpp", "CS-Droid: default_fov",
     "\tnewfov = HUD_GetFOV();\n",
     "\tnewfov = HUD_GetFOV();\n"
     "\t// CS-Droid: default_fov replaces the normal 90, scope zoom values are kept\n"
     "\tif( newfov == 0 || newfov == 90 )\n"
     "\t\tnewfov = (int)default_fov->value;\n")

# FOV below 90 must not count as zoomed (scopes are 55 or less)
edit("ammo.cpp", "m_iFOV > 55", "if( gHUD.m_iFOV >= 90 )", "if( gHUD.m_iFOV > 55 )")

# save the setting across restarts
edit("hud.cpp", 'CVAR_CREATE( "default_fov", "90", FCVAR_ARCHIVE )',
     'CVAR_CREATE( "default_fov", "90", 0 )',
     'CVAR_CREATE( "default_fov", "90", FCVAR_ARCHIVE )')
print("default_fov ok")
