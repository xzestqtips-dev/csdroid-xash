# Cut long names before the DEAD / Bomb / VIP / kit label instead of drawing under it.
p = "cs16-client/cl_dll/hud/scoreboard.cpp"
s = open(p, errors="surrogateescape").read()
old = "\t\tDrawUtils::DrawHudString( g_Columns[COL_NAME].start + nameoffset, ypos, g_Columns[COL_NAME].start + 350, pl_info->name, r, g, b );\n"
if "csdNameEnd" not in s:
    if s.count(old) != 1:
        raise SystemExit("scoreboard-names: anchor not found")
    new = '''		// room for this row's status label, measured in the current language
		const char *csdLabel = NULL;
		if( cl_showplayerversion->value != 0.0f )
			csdLabel = gEngfuncs.PlayerInfo_ValueForKey( best_player, "cscl_ver" );
		else if( team && stricmp( team, "SPECTATOR" ))
		{
			if( g_PlayerExtraInfo[best_player].dead )
				csdLabel = Localize( "#Cstrike_DEAD" );
			else if( g_PlayerExtraInfo[best_player].has_c4 )
				csdLabel = Localize( "#Cstrike_BOMB" );
			else if( g_PlayerExtraInfo[best_player].vip )
				csdLabel = Localize( "#Cstrike_VIP" );
			else if( g_PlayerExtraInfo[best_player].has_defuse_kit )
				csdLabel = Localize( "#Cstrike_DEFUSE_KIT" );
		}
		int csdNameEnd = g_Columns[COL_ATTRIB].start - 8;
		if( csdLabel && csdLabel[0] )
			csdNameEnd -= DrawUtils::HudStringLen( csdLabel );

		DrawUtils::DrawHudString( g_Columns[COL_NAME].start + nameoffset, ypos, csdNameEnd, pl_info->name, r, g, b );
'''
    open(p, "w", errors="surrogateescape").write(s.replace(old, new, 1))
print("ok scoreboard names")
