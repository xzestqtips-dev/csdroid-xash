#!/bin/bash
# CS-Droid: gm_* console commands, game mode presets for the host (ReGameDLL settings).
set -e
python3 - <<'PY'
p = "xash3d-fwgs/engine/client/cl_main.c"
s = open(p).read()
if "CSD_GameMode_f" not in s:
    # every preset sets every one of these, so switching modes leaves nothing behind
    def guns(primary, secondary):
        d = {}
        for side in ("ct", "t"):
            d["mp_%s_default_weapons_primary" % side] = primary
            d["mp_%s_default_weapons_secondary" % side] = secondary
        return d
    base = {"mp_freeforall": 0, "mp_forcerespawn": 0, "mp_round_infinite": 0, "mp_respawn_immunitytime": 0,
            "mp_free_armor": 0, "mp_refill_bpammo_weapons": 0, "mp_infinite_ammo": 0, "mp_buy_anywhere": 0,
            "mp_buytime": 0.75, "mp_give_player_c4": 1, "mp_item_staytime": 300, "mp_weapons_allow_map_placed": 1,
            "mp_startmoney": 800, "mp_freezetime": 3, "mp_roundtime": 2.5, "mp_friendlyfire": 0,
            "mp_maxrounds": 0, "sv_gravity": 800, "csd_gungame": 0}
    base.update(guns("", ""))
    base.update({"mp_ct_default_weapons_secondary": "usp", "mp_t_default_weapons_secondary": "glock18"})
    respawn = {"mp_forcerespawn": 2, "mp_round_infinite": 1, "mp_respawn_immunitytime": 3, "mp_free_armor": 2,
               "mp_refill_bpammo_weapons": 1, "mp_infinite_ammo": 2, "mp_buy_anywhere": 1, "mp_buytime": -1,
               "mp_give_player_c4": 0, "mp_item_staytime": 15, "mp_startmoney": 16000, "mp_freezetime": 0}
    fixed = {"mp_buytime": 0, "mp_weapons_allow_map_placed": 0, "mp_give_player_c4": 0, "mp_item_staytime": 0,
             "mp_free_armor": 2, "mp_refill_bpammo_weapons": 1}
    modes = {
        "casual": {},
        "competitive": {"mp_buytime": 0.33, "mp_freezetime": 15, "mp_roundtime": 1.92, "mp_friendlyfire": 1,
                        "mp_maxrounds": 30},
        "deathmatch": respawn,
        "ffa": dict(respawn, mp_freeforall=1),
        "gungame": dict(respawn, csd_gungame=1, mp_buytime=0, mp_buy_anywhere=0, mp_item_staytime=0,
                        mp_weapons_allow_map_placed=0, mp_freeforall=1),
        "pistols": fixed,
        "awp": dict(fixed, **guns("awp", "deagle")),
        "knife": dict(fixed, **guns("", "")),
        "scoutz": dict(fixed, sv_gravity=250, **guns("scout", "")),
    }
    rows = []
    for name, changes in modes.items():
        assert set(changes) <= set(base), name
        text = "".join('%s \\"%s\\"\\n' % kv for kv in dict(base, **changes).items()) + "sv_restart 1\\n"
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

# Gun Game in the game library: the weapon follows the player's score
python3 - <<'PY'
D = "cs16-client/3rdparty/ReGameDLL_CS/regamedll/dlls/"

def edit(name, old, new):
    p = D + name
    s = open(p, errors="surrogateescape", newline="").read()
    nl = "\r\n" if "\r\n" in s else "\n"
    old, new = old.replace("\n", nl), new.replace("\n", nl)
    if new in s:
        return
    assert s.count(old) == 1, (name, old)
    open(p, "w", errors="surrogateescape", newline="").write(s.replace(old, new, 1))

G = "multiplay_gamerules.cpp"
if "CSD_GunGame" not in open(D + G, errors="surrogateescape").read():
    edit("game.cpp", "\tCVAR_REGISTER(&freeforall);\n",
         "\tCVAR_REGISTER(&freeforall);\n\tCVAR_REGISTER(&csd_gungame);\n")
    edit("game.cpp", 'cvar_t freeforall ', 'cvar_t csd_gungame = { "csd_gungame", "0", FCVAR_SERVER, 0.0f, nullptr };\ncvar_t freeforall ')
    edit("game.h", "extern cvar_t freeforall;\n", "extern cvar_t freeforall;\nextern cvar_t csd_gungame;\n")

    func = r"""// CS-Droid: Gun Game. One kill moves up one weapon; a suicide or team kill moves back down.
static void CSD_GunGame(CBasePlayer *pPlayer)
{
	static const char *const guns[] = {
		"weapon_glock18", "weapon_usp", "weapon_p228", "weapon_deagle", "weapon_fiveseven", "weapon_elite",
		"weapon_m3", "weapon_xm1014", "weapon_tmp", "weapon_mac10", "weapon_mp5navy", "weapon_ump45",
		"weapon_p90", "weapon_galil", "weapon_famas", "weapon_ak47", "weapon_m4a1", "weapon_sg552",
		"weapon_aug", "weapon_scout", "weapon_awp", "weapon_m249", "weapon_knife"
	};
	const int count = sizeof(guns) / sizeof(guns[0]);
	static float nextWin;

	if (!csd_gungame.value)
		return;

	int frags = int(pPlayer->pev->frags);
	if (frags >= count)
	{
		// the second test covers a map change, where the clock starts again
		if (gpGlobals->time > nextWin || nextWin - gpGlobals->time > 10.0f)
		{
			nextWin = gpGlobals->time + 10.0f;
			UTIL_ClientPrintAll(HUD_PRINTCENTER, "%s wins Gun Game!", STRING(pPlayer->pev->netname));
			SERVER_COMMAND("sv_restart 5\n");
		}
		return;
	}

	int level = frags < 0 ? 0 : frags;
	int i = pPlayer->entindex();
	if (!pPlayer->IsAlive() || s_csdGunLevel[i] == level + 1)
		return;

	s_csdGunLevel[i] = level + 1;
	pPlayer->RemoveAllItems(FALSE);
	pPlayer->GiveNamedItemEx("weapon_knife");
	if (level < count - 1)
	{
		auto pItem = static_cast<CBasePlayerItem *>(pPlayer->GiveNamedItemEx(guns[level]));
		if (pItem)
		{
			pPlayer->GiveAmmo(pItem->iMaxAmmo1(), pItem->pszAmmo1(), pItem->iMaxAmmo1());
			pPlayer->SelectItem(guns[level]);
		}
	}
}

"""
    think = "void CHalfLifeMultiplay::PlayerThink(CBasePlayer *pPlayer)\n{\n"
    edit(G, think, func + think + "\tCSD_GunGame(pPlayer);\n\n")
    spawn = "\tpPlayer->pev->weapons |= (1 << WEAPON_SUIT);\n\tpPlayer->OnSpawnEquip();\n"
    edit(G, spawn, spawn + "\ts_csdGunLevel[pPlayer->entindex()] = 0;\n")
    # declared at the top so both functions see it
    p = D + G
    s = open(p, errors="surrogateescape", newline="").read()
    nl = "\r\n" if "\r\n" in s else "\n"
    top = s.index("LINK_HOOK_")
    s = s[:top] + "static int s_csdGunLevel[MAX_CLIENTS + 1];" + nl + s[top:]
    open(p, "w", errors="surrogateescape", newline="").write(s)
print("gun game added")
PY
