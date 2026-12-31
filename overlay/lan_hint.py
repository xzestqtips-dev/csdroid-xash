# Hosting a LAN game: show on screen what friends have to type to join.
# When a game you host (2 or more players) starts, the engine runs "myip hint": it prints the
# addresses as before and shows the best "connect ip:port" on screen.
#   csd_lanhint 0/1   show the hint when you host (default 1, saved)
#   csd_lancopy 0/1   also copy it to the clipboard (default 0, saved)
E = "xash3d-fwgs/engine/"

def edit(p, pairs, tag):
    s = open(E + p).read()
    if tag in s:
        return
    for a, b in pairs:
        assert s.count(a) == 1, (p, a[:60], s.count(a))
        s = s.replace(a, b, 1)
    open(E + p, "w").write(s)
    print("ok", tag)

edit("common/net_ws.c", [(
 'Platform_SetClipboardText( best );\n\tCon_Printf( "(copied to the clipboard)\\n" );\n',
 '// CS-Droid: the automatic hint only copies with csd_lancopy 1; typing myip always copies\n'
 '\tif( Cmd_Argc() <= 1 || Cvar_VariableInteger( "csd_lancopy" ))\n'
 '\t{\n'
 '\t\tPlatform_SetClipboardText( best );\n'
 '\t\tCon_Printf( "(copied to the clipboard)\\n" );\n'
 '\t}\n'
 '#if !XASH_DEDICATED\n'
 '\t// CS-Droid: csd_lanhint - "myip hint" also shows the address on screen\n'
 '\tif( Cmd_Argc() > 1 && !Q_stricmp( Cmd_Argv( 1 ), "hint" ))\n'
 '\t{\n'
 '\t\tchar hint[192];\n\n'
 '\t\tQ_snprintf( hint, sizeof( hint ), "Friends join with:\\n%s", best );\n'
 '\t\tCL_CenterPrint( hint, 0.30f );\n'
 '\t}\n'
 '#endif\n')], "csd_lanhint")

edit("client/cl_main.c", [
 ('static CVAR_DEFINE_AUTO( cl_resend,',
  'static CVAR_DEFINE_AUTO( csd_lanhint, "1", FCVAR_ARCHIVE, "show how friends can join when you host a game" );\n'
  'static CVAR_DEFINE_AUTO( csd_lancopy, "0", FCVAR_ARCHIVE, "copy the join address to the clipboard when you host a game" );\n'
  'static CVAR_DEFINE_AUTO( cl_resend,'),
 ('\tCvar_RegisterVariable( &cl_ticket_generator );\n',
  '\tCvar_RegisterVariable( &cl_ticket_generator );\n\tCvar_RegisterVariable( &csd_lanhint );\n\tCvar_RegisterVariable( &csd_lancopy );\n'),
 ('\t\tcl.proxy_redirect = false;\n\t\tbreak;\n',
  '\t\tcl.proxy_redirect = false;\n'
  '\t\t// CS-Droid: tell the host how friends can join (csd_lanhint)\n'
  '\t\tif( csd_lanhint.value && SV_Active() && cl.maxclients > 1 && !Host_IsDedicated( ))\n'
  '\t\t\tCbuf_AddText( "myip hint\\n" );\n'
  '\t\tbreak;\n')], "csd_lanhint")
