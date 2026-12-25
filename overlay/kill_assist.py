# kill feed assists: the server already sends the assistant, the client never read it
p = "cs16-client/cl_dll/death.cpp"
s = open(p, errors="surrogateescape").read()
a = "\trgDeathNoticeList[i].iHeadShotId = headshot;\n"
if "csdAssist" not in s:
    if s.count(a) != 1:
        raise SystemExit("kill-assist: anchor not found")
    code = '''
	// CS-Droid: show "Killer + Assistant"
	int csdFlags = reader.ReadLong();
	if( csdFlags > 0 && ( csdFlags & 0x002 ))
	{
		if( csdFlags & 0x001 ) // victim position comes first
			for( int c = 0; c < 3; c++ )
				reader.ReadCoord();

		int csdAssist = reader.ReadByte();
		if( csdAssist >= 1 && csdAssist <= MAX_PLAYERS && g_PlayerInfoList[csdAssist].name
			&& !rgDeathNoticeList[i].bSuicide )
		{
			strlcat( rgDeathNoticeList[i].szKiller, " + ", sizeof( rgDeathNoticeList[i].szKiller ));
			strlcat( rgDeathNoticeList[i].szKiller, g_PlayerInfoList[csdAssist].name, sizeof( rgDeathNoticeList[i].szKiller ));
		}
	}
'''
    open(p, "w", errors="surrogateescape").write(s.replace(a, a + code, 1))
print("ok kill assist")
