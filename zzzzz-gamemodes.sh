#!/bin/bash
# CS-Droid: gm_* console commands, game mode presets for the host (ReGameDLL settings).
set -e
python3 - <<'PY'
p = "xash3d-fwgs/engine/client/cl_main.c"
s = open(p).read()
if "CSD_GameMode_f" not in s:
    # every preset sets every one of these, so switching modes leaves nothing behind
    keys = ("freeforall forcerespawn round_infinite respawn_immunitytime free_armor refill_bpammo_weapons "
            "infinite_ammo buy_anywhere buytime give_player_c4 item_staytime startmoney freezetime roundtime "
            "friendlyfire maxrounds").split()
    modes = {
        #               ffa resp inf imm armor refill ammo buyany buytime c4 stay money freeze round ff rounds
        "casual":      "0 0 0 0 0 0 0 0 0.75 1 300 800 3 2.5 0 0",
        "competitive": "0 0 0 0 0 0 0 0 0.33 1 300 800 15 1.92 1 30",
        "deathmatch":  "0 2 1 3 2 1 2 1 -1 0 15 16000 0 0 0 0",
        "ffa":         "1 2 1 3 2 1 2 1 -1 0 15 16000 0 0 0 0",
    }
    rows = []
    for name, values in modes.items():
        v = values.split()
        assert len(v) == len(keys), name
        text = "".join("mp_%s %s\\n" % kv for kv in zip(keys, v)) + "sv_restart 1\\n"
        rows.append('\t\t{ "gm_%s", "%s" },' % (name, text))
    func = r'''static void CSD_GameMode_f( void )
{
	static const struct { const char *name, *cfg; } modes[] =
	{
@ROWS@
	};

	if( !SV_Active( ))
	{
		Con_Printf( "Start a game first, then type %s\n", Cmd_Argv( 0 ));
		return;
	}

	for( size_t i = 0; i < sizeof( modes ) / sizeof( modes[0] ); i++ )
	{
		if( !Q_stricmp( Cmd_Argv( 0 ), modes[i].name ))
			Cbuf_AddText( modes[i].cfg );
	}
}

'''.replace("@ROWS@", "\n".join(rows))
    head = "void CL_InitLocal( void )\n{\n"
    assert s.count(head) == 1
    reg = "".join('\tCmd_AddRestrictedCommand( "gm_%s", CSD_GameMode_f, "game mode preset" );\n' % n for n in modes)
    s = s.replace(head, func + head + reg, 1)
    open(p, "w").write(s)
print("game modes added")
PY
