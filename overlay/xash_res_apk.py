# The remaining differences from xash3d-app 1.4. Runs after xash_res_parity.py.
J = "xash3d-fwgs/android/app/src/main/java/su/xash/engine/XashActivity.java"
E = "xash3d-fwgs/engine/client/vid_common.c"

def edit(path, old, new):
    s = open(path).read()
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("xash-res-apk: anchor not found in %s: %r" % (path, old[:60]))
    open(path, "w").write(s.replace(old, new, 1))

# 1. the official app has no touch_native_aspect: buttons follow the engine's stock rules
edit(J, 'argv += " +set touch_native_aspect " + na + " -width " + cfw + " -height " + cfh;',
        'if (!argv.contains("-width") && !argv.contains("-height"))\n\t\t\t\targv += " -width " + cfw + " -height " + cfh;')
edit(J, "\t\t\tfloat na = nativeH / (float) nativeW;\n", "")

# 2. keep SDL's idea of the view size for mouse and pen input
edit(J, "\t\t\t\tsuper.surfaceChanged(holder, format, width, height);\n",
        "\t\t\t\tsuper.surfaceChanged(holder, format, width, height);\n"
        "\t\t\t\tif (csdReqW > 0 && getWidth() > 0 && getHeight() > 0) {\n"
        "\t\t\t\t\tmWidth = getWidth();\n\t\t\t\t\tmHeight = getHeight();\n\t\t\t\t}\n")

# 3. apply the size again on resume and when focus returns
edit(J, "\t// CS-Droid: make the game surface fill its parent",
        "\tprivate void csdReapply() {\n"
        "\t\tif (csdReqW <= 0 || mSurface == null) return;\n"
        "\t\tcsdStretch();\n"
        "\t\tmSurface.getHolder().setFixedSize(csdReqW, csdReqH);\n\t}\n\n"
        "\t@Override\n\tprotected void onResume() {\n\t\tsuper.onResume();\n\t\tcsdReapply();\n\t}\n\n"
        "\t@Override\n\tpublic void onWindowFocusChanged(boolean hasFocus) {\n"
        "\t\tsuper.onWindowFocusChanged(hasFocus);\n\t\tif (hasFocus) csdReapply();\n\t}\n\n"
        "\t// CS-Droid: make the game surface fill its parent")

# 4. custom sizes that are a standard resolution get one extra line of height
sizes = ("640x480 800x600 1024x768 1152x864 1280x720 1280x800 1280x960 1280x1024 1360x768 1366x768 "
         "1440x900 1600x900 1600x1200 1680x1050 1920x1080 1920x1200 2048x1152 2560x1080 2560x1440 "
         "2560x1600 3440x1440 3840x2160").split()
table = ", ".join("{ %s, %s }" % tuple(x.split("x")) for x in sizes)
edit(E, "\t\th = bound( 200, h, 8192 );\n\t}\n",
        "\t\th = bound( 200, h, 8192 );\n\n"
        "\t\t// as the official app does\n"
        "\t\tstatic const int std_sizes[][2] = { " + table + " };\n"
        "\t\tfor( int i = 0; i < ARRAYSIZE( std_sizes ); i++ )\n"
        "\t\t{\n\t\t\tif( w == std_sizes[i][0] && h == std_sizes[i][1] )\n\t\t\t{\n\t\t\t\th++;\n\t\t\t\tbreak;\n\t\t\t}\n\t\t}\n\t}\n")
print("ok xash res apk")
