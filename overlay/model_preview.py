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
