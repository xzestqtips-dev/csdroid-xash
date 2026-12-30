# Radar teammates moved in jumps. The server sends a teammate's position once a second, and only when they
# moved 64+ units. Two fixes:
#  - client (works on any server): a teammate we can see uses the smooth entity origin, anyone else glides to
#    the newest reported position instead of jumping to it
#  - server (games hosted on the phone): update 4 times a second, from 16 units of movement
def edit(path, old, new):
    s = open(path, "rb").read()
    crlf = b"\r\n" in s
    old, new = [x.replace("\n", "\r\n" if crlf else "\n").encode() for x in (old, new)]
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("radar-smooth: anchor not found in " + path)
    open(path, "wb").write(s.replace(old, new))

R = "cs16-client/cl_dll/hud/radar.cpp"

edit(R, "int CHudRadar::MsgFunc_Radar(const char *pszName,  int iSize, void *pbuf )\n{",
"""// CS-Droid: smooth radar. Newest reported position per player, and whether it has been used yet.
static Vector g_csdRadarTarget[MAX_PLAYERS + 2];
static bool g_csdRadarHave[MAX_PLAYERS + 2];

static void CSD_RadarSmooth( float flTime )
{
	static float lastTime = 0.0f;
	float dt = flTime - lastTime;
	lastTime = flTime;
	if( dt < 0.0f || dt > 0.25f )
		dt = 0.0f;

	cl_entity_t *local = gEngfuncs.GetLocalPlayer();
	const float k = dt * 10.0f > 1.0f ? 1.0f : dt * 10.0f;

	for( int i = 1; i <= MAX_PLAYERS; i++ )
	{
		if( !local || i == local->index || g_PlayerExtraInfo[i].dead )
			continue;

		cl_entity_t *e = gEngfuncs.GetEntityByIndex( i );

		if( e && e->player && e->index == i && e->curstate.messagenum == local->curstate.messagenum )
		{
			// in view: the interpolated entity position is exact and smooth
			g_PlayerExtraInfo[i].origin = e->origin;
			g_csdRadarTarget[i] = e->origin;
			g_csdRadarHave[i] = false;
		}
		else if( g_csdRadarHave[i] )
		{
			Vector d = g_csdRadarTarget[i] - g_PlayerExtraInfo[i].origin;

			if( d.Length() > 1500.0f )
				g_PlayerExtraInfo[i].origin = g_csdRadarTarget[i];	// teleport or new round
			else
				g_PlayerExtraInfo[i].origin = g_PlayerExtraInfo[i].origin + d * k;
		}
	}
}

int CHudRadar::MsgFunc_Radar(const char *pszName,  int iSize, void *pbuf )
{""")

edit(R, "\tg_PlayerExtraInfo[index].origin.x = reader.ReadCoord();\n\tg_PlayerExtraInfo[index].origin.y = reader.ReadCoord();\n\tg_PlayerExtraInfo[index].origin.z = reader.ReadCoord();\n\treturn 1;\n}\n\nbool CHudRadar::FlashTime",
"""	Vector csdPos;
	csdPos.x = reader.ReadCoord();
	csdPos.y = reader.ReadCoord();
	csdPos.z = reader.ReadCoord();

	if( !g_csdRadarHave[index] && g_PlayerExtraInfo[index].origin.Length() < 1.0f )
		g_PlayerExtraInfo[index].origin = csdPos;	// first report: nothing to glide from

	g_csdRadarTarget[index] = csdPos;
	g_csdRadarHave[index] = true;
	return 1;
}

bool CHudRadar::FlashTime""")

edit(R, "int CHudRadar::Draw(float flTime)\n{\n", "int CHudRadar::Draw(float flTime)\n{\n\tCSD_RadarSmooth( flTime );\n\n")

W = "cs16-client/3rdparty/ReGameDLL_CS/regamedll/dlls/player.cpp"
edit(W, "\t\tm_tmNextRadarUpdate = gpGlobals->time + 1.0f;", "\t\tm_tmNextRadarUpdate = gpGlobals->time + 0.25f;")
edit(W, "\t\tconst float flToleranceDist = 64.0f;\n\t\tif ((pev->origin - m_vLastOrigin)", "\t\tconst float flToleranceDist = 16.0f;\n\t\tif ((pev->origin - m_vLastOrigin)")
print("ok radar smooth")
