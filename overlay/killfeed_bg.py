# Kill feed background, drawn to match the reference screenshot (1280x720 view):
#  - every row sits in a dark translucent box, rows 30 px apart, 23 px tall, 2 px border
#  - kills you made: red border; deaths of yours: red filled box with red border
#  - weapon icons white, a little margin from the right edge
# Setting: hud_deathnotice_bg = opacity of the dark box, 0 (off, retail look) to 1; default 0.35.
# Skipped with a WARN line, not a build failure, if an anchor is missing.
def rd(p):
    return open(p, errors="surrogateescape").read()

def wr(p, s):
    open(p, "w", errors="surrogateescape").write(s)

C = "cs16-client/cl_dll/"
try:
    h = rd(C + "hud.cpp")
    d = rd(C + "death.cpp")
except OSError:
    print("WARN killfeed-bg: file missing")
    raise SystemExit

if "hud_deathnotice_bg" in h or "CS-Droid: kill feed" in d:
    raise SystemExit

H1 = '\tCVAR_CREATE( "cl_minviewmodel", "0", FCVAR_ARCHIVE );'
pairs = [
 # who is the local player in each row
 ("\tint iHeadShotId;\n};",
  "\tint iHeadShotId;\n\tbool bCsdKillerMe, bCsdVictimMe; /* CS-Droid: kill feed - is the local player in this row */\n};"),
 ("\t// Is it a non-player object kill?\n",
  "\trgDeathNoticeList[i].bCsdKillerMe = killer_this_player;\n"
  "\trgDeathNoticeList[i].bCsdVictimMe = ( victim >= 1 && victim <= MAX_PLAYERS && g_PlayerInfoList[victim].thisplayer );\n\n"
  "\t// Is it a non-player object kill?\n"),
 # per-frame setup
 ("\tint x, y, r, g, b, i;\n",
  "\tint x, y, r, g, b, i;\n"
  "\tint csd_pitch = 20, csd_pad = 0; /* CS-Droid: kill feed - row spacing and right margin */\n"
  "\tfloat csd_bg = 0.0f;\n\n"
  "\t{\n\t\tstatic cvar_t *bgc = gEngfuncs.pfnGetCvarPointer( \"hud_deathnotice_bg\" );\n\n"
  "\t\tcsd_bg = bgc ? bgc->value : 0.0f;\n"
  "\t\tif( csd_bg > 1.0f )\n\t\t\tcsd_bg = 1.0f;\n"
  "\t\tif( csd_bg > 0.0f )\n\t\t{\n"
  "\t\t\tcsd_pitch = ScreenHeight * 30 / 720;\n"
  "\t\t\tcsd_pad = ScreenWidth * 26 / 1280;\n\t\t}\n\t}\n"),
 ("\t\t\t\ty = YRES(DEATHNOTICE_TOP) + 2 + (20 * i);  //!!!\n",
  "\t\t\t\ty = YRES(DEATHNOTICE_TOP) + 2 + (20 * i);  //!!!\n"
  "\t\t\t\tif( csd_bg > 0.0f )\n\t\t\t\t\ty = ScreenHeight * 16 / 720 + csd_pitch * i;\n"),
 ("\t\t\t\ty = ScreenHeight / 5 + 2 + (20 * i);\n",
  "\t\t\t\ty = ScreenHeight / 5 + 2 + (csd_pitch * i);\n"),
 ("\t\t\tx = ScreenWidth - DrawUtils::ConsoleStringLen(rgDeathNoticeList[i].szVictim) - (gHUD.GetSpriteRect(id).Width());\n",
  "\t\t\tx = ScreenWidth - csd_pad - DrawUtils::ConsoleStringLen(rgDeathNoticeList[i].szVictim) - (gHUD.GetSpriteRect(id).Width());\n"),
 # the box, drawn before the text
 ("\t\t\tif ( !rgDeathNoticeList[i].bSuicide )\n\t\t\t{\n\t\t\t\tx -= (5 + DrawUtils::ConsoleStringLen( rgDeathNoticeList[i].szKiller ) );\n",
  '''\t\t\t/* CS-Droid: kill feed background */
\t\t\tif( csd_bg > 0.0f )
\t\t\t{
\t\t\t\tint left = x, top, wide, tall = ScreenHeight * 23 / 720, edge = ScreenHeight / 360;
\t\t\t\tbool mine = rgDeathNoticeList[i].bCsdKillerMe || rgDeathNoticeList[i].bCsdVictimMe;
\t\t\t\tint fr = 0, fg = 0, fb = 0, fa = (int)( csd_bg * 255.0f );

\t\t\t\tif( edge < 1 )
\t\t\t\t\tedge = 1;

\t\t\t\tif( !rgDeathNoticeList[i].bSuicide )
\t\t\t\t\tleft -= 5 + DrawUtils::ConsoleStringLen( rgDeathNoticeList[i].szKiller );

\t\t\t\tleft -= ScreenWidth * 10 / 1280;
\t\t\t\twide = ScreenWidth - ScreenWidth * 17 / 1280 - left;
\t\t\t\ttop = y + 8 - tall / 2;

\t\t\t\tif( rgDeathNoticeList[i].bCsdVictimMe )
\t\t\t\t{
\t\t\t\t\tfr = 255; fg = 95; fb = 80;
\t\t\t\t\tfa = (int)( csd_bg * 2.4f * 255.0f );
\t\t\t\t\tif( fa > 255 )
\t\t\t\t\t\tfa = 255;
\t\t\t\t}

\t\t\t\tgEngfuncs.pfnFillRGBABlend( left, top, wide, tall, fr, fg, fb, fa );

\t\t\t\tif( mine )
\t\t\t\t{
\t\t\t\t\tgEngfuncs.pfnFillRGBABlend( left, top, wide, edge, 215, 45, 30, 240 );
\t\t\t\t\tgEngfuncs.pfnFillRGBABlend( left, top + tall - edge, wide, edge, 215, 45, 30, 240 );
\t\t\t\t\tgEngfuncs.pfnFillRGBABlend( left, top, edge, tall, 215, 45, 30, 240 );
\t\t\t\t\tgEngfuncs.pfnFillRGBABlend( left + wide - edge, top, edge, tall, 215, 45, 30, 240 );
\t\t\t\t}
\t\t\t}

\t\t\tif ( !rgDeathNoticeList[i].bSuicide )
\t\t\t{
\t\t\t\tx -= (5 + DrawUtils::ConsoleStringLen( rgDeathNoticeList[i].szKiller ) );
'''),
 # white weapon icons
 ("\t\t\tr = 255;  g = 80;\tb = 0;\n",
  "\t\t\tr = 255;  g = 80;\tb = 0;\n\t\t\tif( csd_bg > 0.0f )\n\t\t\t\tr = g = b = 235; /* CS-Droid: kill feed - white icons */\n"),
]
for a, b in pairs:
    if d.count(a) != 1:
        print("WARN killfeed-bg: skipped (anchor not found: %s)" % a[:48].strip().replace("\n", " "))
        raise SystemExit
if h.count(H1) != 1:
    print("WARN killfeed-bg: skipped (hud.cpp anchor)")
    raise SystemExit
for a, b in pairs:
    d = d.replace(a, b)
wr(C + "death.cpp", d)
wr(C + "hud.cpp", h.replace(H1, H1 + '\n\tCVAR_CREATE( "hud_deathnotice_bg", "0.35", FCVAR_ARCHIVE ); /* CS-Droid: kill feed background opacity */', 1))
print("ok killfeed-bg")
