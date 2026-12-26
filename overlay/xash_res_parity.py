# Custom resolution, matched to the official Xash3D app (xash3d-app 1.4), which gives the Android
# surface a fixed size and lets Android scale it. Runs right after xash_res.py. What it adds:
#  - the engine gets "-width W -height H" like the official app does, so its video mode matches
#    the surface from the first frame (the official app passes the same two arguments)
#  - if Android changes the surface size, the chosen size is put back (official surfaceChanged)
#  - sizes under 320x200 are ignored, as in the official app (it falls back to native)
#  - the real screen size is passed to the engine (csd_native_w/h) so that
#    "csd_resscale N" works like the official "resolution scale": width = screen / N
import re

J = "xash3d-fwgs/android/app/src/main/java/su/xash/engine/"
E = "xash3d-fwgs/engine/client/vid_common.c"

def sub(s, a, b, what):
    if s.count(a) != 1:
        raise SystemExit("xash-res-parity: anchor not found (%s)" % what)
    return s.replace(a, b, 1)

# ---- XashActivity.java ----
p = J + "XashActivity.java"
s = open(p).read()
if "csd_native_w" not in s:
    # 1. remember the requested size and keep it
    s = sub(s, "\t\tint fw = getIntent().getIntExtra(\"fixedw\", 0), fh = getIntent().getIntExtra(\"fixedh\", 0);\n\t\tif (fw > 0 && fh > 0 && mSurface != null) {\n",
               "\t\tint fw = getIntent().getIntExtra(\"fixedw\", 0), fh = getIntent().getIntExtra(\"fixedh\", 0);\n\t\tif (fw >= 320 && fh >= 200 && mSurface != null) {\n\t\t\tcsdReqW = fw;\n\t\t\tcsdReqH = fh;\n", "fixed size")
    s = sub(s, "\t\treturn new org.libsdl.app.SDLSurface(ctx) {\n",
               "\t\treturn new org.libsdl.app.SDLSurface(ctx) {\n"
               "\t\t\t// official app: if Android changes the buffer size, put the chosen one back\n"
               "\t\t\t@Override\n"
               "\t\t\tpublic void surfaceChanged(android.view.SurfaceHolder holder, int format, int width, int height) {\n"
               "\t\t\t\tif (csdReqW > 0 && csdReqH > 0 && !csdFixing && (width != csdReqW || height != csdReqH)) {\n"
               "\t\t\t\t\tcsdFixing = true;\n"
               "\t\t\t\t\tholder.setFixedSize(csdReqW, csdReqH);\n"
               "\t\t\t\t\treturn;\n"
               "\t\t\t\t}\n"
               "\t\t\t\tcsdFixing = false;\n"
               "\t\t\t\tsuper.surfaceChanged(holder, format, width, height);\n"
               "\t\t\t}\n\n", "surface class")
    s = sub(s, "\t// CS-Droid: make the game surface fill its parent",
               "\tprivate static int csdReqW, csdReqH;\n\tprivate static boolean csdFixing;\n\n\t// CS-Droid: make the game surface fill its parent", "fields")
    # 2. arguments: -width/-height, and the real screen size for csd_resscale
    old = re.search(r"\t\tint cfw = getIntent\(\)\.getIntExtra\(\"fixedw\", 0\), cfh = getIntent\(\)\.getIntExtra\(\"fixedh\", 0\);\n\t\tif \(cfw > 0 && cfh > 0\) \{\n.*?\n\t\t\}\n", s, re.S)
    if not old:
        raise SystemExit("xash-res-parity: argv block not found")
    s = s.replace(old.group(0),
        "\t\tint cfw = getIntent().getIntExtra(\"fixedw\", 0), cfh = getIntent().getIntExtra(\"fixedh\", 0);\n"
        "\t\tandroid.util.DisplayMetrics dm = new android.util.DisplayMetrics();\n"
        "\t\tgetWindowManager().getDefaultDisplay().getRealMetrics(dm);\n"
        "\t\tint nativeW = Math.max(dm.widthPixels, dm.heightPixels), nativeH = Math.min(dm.widthPixels, dm.heightPixels);\n"
        "\t\t// real screen size (landscape), used by csd_resscale\n"
        "\t\targv += \" +set csd_native_w \" + nativeW + \" +set csd_native_h \" + nativeH;\n"
        "\t\tif (cfw >= 320 && cfh >= 200) {\n"
        "\t\t\tfloat na = nativeH / (float) nativeW;\n"
        "\t\t\targv += \" +set touch_native_aspect \" + na + \" -width \" + cfw + \" -height \" + cfh;\n"
        "\t\t}\n", 1)
    open(p, "w").write(s)
    print("ok XashActivity")

# ---- AssetLoaderActivity.java: same minimum as the official app ----
p = J + "AssetLoaderActivity.java"
s = open(p).read()
a = "if (w >= 160 && h >= 120) return new int[] { w, h };"
if a in s:
    s = s.replace(a, "if (w >= 320 && h >= 200) return new int[] { w, h };")
    open(p, "w").write(s)
    print("ok loader")

# ---- engine: command checks and csd_resscale ----
s = open(E).read()
if "CSD_ResScale_f" not in s:
    s = sub(s, "\tif( w > 0 || h > 0 )\n\t{\n\t\tw = bound( 160, w, 8192 );\n\t\th = bound( 120, h, 8192 );\n\t}\n\telse w = h = 0;\n",
               "\tif( w > 0 || h > 0 )\n\t{\n\t\t// same limit as the official app: below 320x200 it would fall back to native\n\t\tif( w < 320 || h < 200 )\n\t\t{\n\t\t\tCon_Printf( S_ERROR \"csd_setres: the smallest size is 320 200\\n\" );\n\t\t\treturn;\n\t\t}\n\t\tw = bound( 320, w, 8192 );\n\t\th = bound( 200, h, 8192 );\n\t}\n\telse w = h = 0;\n", "setres limits")
    s = sub(s, "void VID_Init( void )\n{",
               "static void CSD_ResScale_f( void )\n{\n"
               "\tint nw = Cvar_VariableInteger( \"csd_native_w\" ), nh = Cvar_VariableInteger( \"csd_native_h\" );\n"
               "\tfloat scale;\n\tint w, h;\n\n"
               "\tif( Cmd_Argc() != 2 || nw <= 0 || nh <= 0 )\n\t{\n"
               "\t\tCon_Printf( S_USAGE \"csd_resscale <scale>  (screen is %d x %d; 1 = native, 2 = half, 0.5 is the smallest value)\\n\", nw, nh );\n"
               "\t\treturn;\n\t}\n\n"
               "\tscale = Q_atof( Cmd_Argv( 1 ));\n"
               "\tif( scale < 0.5f )\n\t{\n\t\tCon_Printf( S_ERROR \"csd_resscale: the scale must be 0.5 or more\\n\" );\n\t\treturn;\n\t}\n\n"
               "\t// the official app's formula: screen size divided by the scale\n"
               "\tw = (int)( nw / scale );\n\th = (int)( nh / scale );\n"
               "\tif( w < 320 || h < 200 )\n\t{\n\t\tCon_Printf( S_ERROR \"csd_resscale: %d x %d is below the smallest size, 320 x 200\\n\", w, h );\n\t\treturn;\n\t}\n\n"
               "\tCon_Printf( \"Render resolution %d x %d\\n\", w, h );\n"
               "\tHost_WriteConfig();\n\tAndroid_ApplyResolution( w, h );\n}\n#endif\n\nvoid VID_Init( void )\n{", "resscale")
    # the original #if XASH_ANDROID ... #endif that wraps CSD_SetRes_f closes before; make sure ours is guarded too
    s = sub(s, "static void CSD_ResScale_f( void )", "#if XASH_ANDROID\nstatic void CSD_ResScale_f( void )", "guard")
    s = sub(s, "\tCmd_AddRestrictedCommand( \"csd_setres\", CSD_SetRes_f, \"set render resolution and restart the app\" );\n",
               "\tCmd_AddRestrictedCommand( \"csd_setres\", CSD_SetRes_f, \"set render resolution and restart the app\" );\n"
               "\tCmd_AddRestrictedCommand( \"csd_resscale\", CSD_ResScale_f, \"set the render resolution as a fraction of the screen (2 = half) and restart the app\" );\n", "register")
    open(E, "w").write(s)
    print("ok engine")
