# Scoreboard closer to CS 1.6: smaller text, names no longer run into the DEAD / BOMB / VIP column,
# and the health and money columns only take room when they are switched on.
# New setting: cl_scoreboard_fontsize (0 smallest, 1, 2 = the console font sizes; -1 = leave as is).
# Skipped with a WARN line, not a build failure, if an anchor is missing.
p = "cs16-client/cl_dll/hud/scoreboard.cpp"
try:
    s = open(p, errors="surrogateescape").read()
except OSError:
    print("WARN scoreboard-cs16: no scoreboard.cpp")
    raise SystemExit

if "CS-Droid: scoreboard" in s:
    raise SystemExit

pairs = [
 # the setting
 ('\tcl_show_scoreboard_on_death = CVAR_CREATE( "cl_show_scoreboard_on_death", "0", FCVAR_ARCHIVE );\n',
  '\tcl_show_scoreboard_on_death = CVAR_CREATE( "cl_show_scoreboard_on_death", "0", FCVAR_ARCHIVE );\n'
  '\tCVAR_CREATE( "cl_scoreboard_fontsize", "0", FCVAR_ARCHIVE ); /* CS-Droid: scoreboard text size */\n'),
 # smaller text: use another console font size while the scoreboard is drawn
 ('\treturn DrawScoreboard(flTime);\n}\n',
  '\t{ /* CS-Droid: scoreboard - smaller text */\n'
  '\t\tcvar_t *size = gEngfuncs.pfnGetCvarPointer( "cl_scoreboard_fontsize" );\n'
  '\t\tcvar_t *font = gEngfuncs.pfnGetCvarPointer( "con_fontsize" );\n'
  '\t\tfloat saved = font ? font->value : 1.0f;\n'
  '\t\tint ret;\n\n'
  '\t\tif( size && font && size->value >= 0.0f )\n'
  '\t\t\tgEngfuncs.Cvar_SetValue( "con_fontsize", size->value );\n\n'
  '\t\tret = DrawScoreboard( flTime );\n\n'
  '\t\tif( size && font && size->value >= 0.0f )\n'
  '\t\t\tgEngfuncs.Cvar_SetValue( "con_fontsize", saved );\n\n'
  '\t\treturn ret;\n\t}\n}\n'),
 # names stop at their own column, not 350 pixels from its start
 ('g_Columns[COL_NAME].start + 350, pl_info->name',
  'min( g_Columns[COL_NAME].start + 350, g_Columns[COL_NAME].end ), pl_info->name'),
 # the DEAD column only needs the width of the words it really shows
 ('g_Columns[COL_ATTRIB].start - DrawUtils::HudStringLen( "#Cstrike_DEFUSE_KIT" );',
  'g_Columns[COL_ATTRIB].start - max( DrawUtils::HudStringLen( Localize( "#Cstrike_DEFUSE_KIT" )), DrawUtils::HudStringLen( Localize( "#Cstrike_DEAD" )));'),
 # no room for the health and money columns unless they are shown
 ('\tg_Columns[COL_ATTRIB] = Column( g_Columns[COL_HP].end - 10 );\n',
  '\tif( !gHUD.m_pShowHealth->value && !gHUD.m_pShowMoney->value ) /* CS-Droid: scoreboard - columns off */\n\t{\n'
  '\t\tg_Columns[COL_MONEY].start = g_Columns[COL_MONEY].end = g_Columns[COL_KILLS].end;\n'
  '\t\tg_Columns[COL_HP].start = g_Columns[COL_HP].end = g_Columns[COL_KILLS].end;\n\t}\n\n'
  '\tg_Columns[COL_ATTRIB] = Column( g_Columns[COL_HP].end - 10 );\n'),
 ('\tDrawUtils::DrawHudStringReverse( g_Columns[COL_HP].start, ypos, g_Columns[COL_HP].end, g_Columns[COL_HP].name,',
  '\tif( gHUD.m_pShowHealth->value ) DrawUtils::DrawHudStringReverse( g_Columns[COL_HP].start, ypos, g_Columns[COL_HP].end, g_Columns[COL_HP].name,'),
 ('\tDrawUtils::DrawHudStringReverse( g_Columns[COL_MONEY].start, ypos, g_Columns[COL_MONEY].end, g_Columns[COL_MONEY].name,',
  '\tif( gHUD.m_pShowMoney->value ) DrawUtils::DrawHudStringReverse( g_Columns[COL_MONEY].start, ypos, g_Columns[COL_MONEY].end, g_Columns[COL_MONEY].name,'),
]
for a, b in pairs:
    if s.count(a) != 1:
        print("WARN scoreboard-cs16: skipped (anchor not found: %s)" % a[:50].strip())
        raise SystemExit
for a, b in pairs:
    s = s.replace(a, b)
open(p, "w", errors="surrogateescape").write(s)
print("ok scoreboard-cs16")
