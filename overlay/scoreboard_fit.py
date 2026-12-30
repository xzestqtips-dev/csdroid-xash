# 1) Scoreboard: the 1.6 layout is 640x480 units, but the game text is a fixed pixel size, so on a phone the
#    columns were too narrow for it (Score -> "core", Deaths -> "aths", names cut). Widen the panel sideways to
#    fit the text height (never taller, never wider than the screen). Rows and the vertical layout stay the same.
# 2) Radar: stays round with the scoreboard open, whatever an old saved config says
#    (hud_radar_square_with_scoreboard is no longer used).
def edit(path, old, new):
    s = open(path, "rb").read()
    crlf = b"\r\n" in s
    old, new = [x.replace("\n", "\r\n" if crlf else "\n").encode() for x in (old, new)]
    if new in s:
        return
    if s.count(old) != 1:
        print("WARN scoreboard-fit: anchor not found in " + path)
        return
    open(path, "wb").write(s.replace(old, new))

C = "cs16-client/cl_dll/"
edit(C + "hud/scoreboard.cpp",
"\t\tconst float k = ScreenHeight / 480.0f;\n\t\tconst float ox = ( ScreenWidth - 640.0f * k ) * 0.5f;\n#define PX( v ) ((int)( ox + (v) * k + 0.5f ))\n",
"""\t\tconst float k = ScreenHeight / 480.0f;
\t\tfloat kx = gHUD.GetCharHeight() / 13.0f;	// CS-Droid: widen to fit the text
\t\tif( kx > ScreenWidth / 640.0f ) kx = ScreenWidth / 640.0f;
\t\tif( kx < k ) kx = k;
\t\tconst float ox = ( ScreenWidth - 640.0f * kx ) * 0.5f;
#define PX( v ) ((int)( ox + (v) * kx + 0.5f ))
""")
edit(C + "hud/radar.cpp",
"\treturn gEngfuncs.pfnGetCvarFloat( \"hud_radar_square\" ) != 0.0f\n\t\t|| ( CSD_Scores() && gEngfuncs.pfnGetCvarFloat( \"hud_radar_square_with_scoreboard\" ) != 0.0f );",
"\treturn gEngfuncs.pfnGetCvarFloat( \"hud_radar_square\" ) != 0.0f;")
print("ok scoreboard fit")
