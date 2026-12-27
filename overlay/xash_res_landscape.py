# The game is locked to landscape. SDL ignores a surface that is taller than wide by 1.2 times
# or more in a landscape activity ("Skip .. Surface is not ready"), so the game never starts.
# A custom size such as 640x800 (ratio 1.25) therefore hangs the launch. Fix: the longer side is
# always the width. 640x800 becomes 800x640 (same pixel count). Sizes that were saved the old
# way are fixed when read, so an already broken install starts again after updating.
J = "xash3d-fwgs/android/app/src/main/java/su/xash/engine/AssetLoaderActivity.java"
E = "xash3d-fwgs/engine/client/vid_common.c"

def edit(path, old, new, tag):
    s = open(path).read()
    if tag in s:
        return
    if s.count(old) != 1:
        raise SystemExit("xash-res-landscape: anchor not found in %s: %r" % (path, old[:60]))
    open(path, "w").write(s.replace(old, new, 1))
    print("ok", tag)

edit(J, "int w = Integer.parseInt(t[0]), h = Integer.parseInt(t[1]);\n",
        "int w = Integer.parseInt(t[0]), h = Integer.parseInt(t[1]);\n"
        "\t\t\tif (w < h) { int sw = w; w = h; h = sw; } // landscape only, see xash_res_landscape.py\n",
        "landscape only, see xash_res_landscape.py")

edit(E, "\t\tw = bound( 320, w, 8192 );\n\t\th = bound( 200, h, 8192 );\n",
        "\t\tw = bound( 320, w, 8192 );\n\t\th = bound( 200, h, 8192 );\n"
        "\n\t\t// the game is landscape only; a taller-than-wide surface is ignored by SDL and the game never starts\n"
        "\t\tif( h > w )\n\t\t{\n\t\t\tint t = w;\n\n\t\t\tw = h;\n\t\t\th = t;\n"
        "\t\t\tCon_Printf( \"csd_setres: the game is landscape only, using %d x %d\\n\", w, h );\n\t\t}\n",
        "the game is landscape only; a taller-than-wide")
