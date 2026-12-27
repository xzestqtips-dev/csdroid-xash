# hud_hide_* cvars: switch single HUD elements off (health, armor, ammo, money, timer, ...).
# Skipped with a WARN line, not a build failure, if an anchor is missing.
def edit(path, pairs, tag):
    try:
        s = open(path, errors="surrogateescape").read()
    except OSError:
        print("WARN hud-hide: no %s" % path)
        return
    if tag in s:
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print("WARN hud-hide: skipped (anchor not found in %s)" % path)
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(path, "w", errors="surrogateescape").write(s)
    print("ok", tag)

C = "cs16-client/cl_dll/"
HIDE = [  # cvar, HUD member(s)
    ("hud_hide_health", ["m_Health"]),
    ("hud_hide_armor", ["m_Battery"]),
    ("hud_hide_ammo", ["m_Ammo", "m_AmmoSecondary"]),
    ("hud_hide_money", ["m_Money"]),
    ("hud_hide_timer", ["m_Timer"]),
    ("hud_hide_radar", ["m_Radar"]),
    ("hud_hide_flashlight", ["m_Flash"]),
    ("hud_hide_icons", ["m_StatusIcons"]),
    ("hud_hide_deathnotices", ["m_DeathNotice"]),
]

edit(C + "hud.cpp", [(
 '\tCVAR_CREATE( "hud_saytext_gap", "0", FCVAR_ARCHIVE );',
 '\tCVAR_CREATE( "hud_saytext_gap", "0", FCVAR_ARCHIVE );\n\t/* CS-Droid: hud_hide_* - switch single HUD elements off */\n' +
 "".join('\tCVAR_CREATE( "%s", "0", FCVAR_ARCHIVE );\n' % c for c, _ in HIDE).rstrip("\n"))],
 "CS-Droid: hud_hide_* - switch")

body = ""
for c, members in HIDE:
    cond = " || ".join("pList->p == &%s" % m for m in members)
    body += '\t\t\t\t\tstatic cvar_t *%s = gEngfuncs.pfnGetCvarPointer( "%s" );\n' % (c, c)
    body += '\t\t\t\t\tif( %s && %s->value && ( %s ))\n\t\t\t\t\t\tcontinue;\n' % (c, c, cond)
edit(C + "hud_redraw.cpp", [(
 '\t\t\t\tpList->p->Draw( flTime );\n',
 '\t\t\t\t{ /* CS-Droid: hud_hide_* */\n' + body + '\t\t\t\t}\n\t\t\t\tpList->p->Draw( flTime );\n')],
 "CS-Droid: hud_hide_* */")
