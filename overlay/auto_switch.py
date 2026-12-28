# After a grenade throw, go back to the primary (or the pistol). After buying a gun, equip it.
# Server side, so it applies to games hosted on the phone.
D = "cs16-client/3rdparty/ReGameDLL_CS/regamedll/dlls/"

def edit(path, old, new):
    s = open(D + path, "rb").read()
    old, new = [x.replace("\n", "\r\n" if b"\r\n" in s else "\n").encode() for x in (old, new)]
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("auto-switch: anchor not found in " + path)
    open(D + path, "wb").write(s.replace(old, new))

back = """
#ifndef CLIENT_DLL
		const int csdSlots[] = { PRIMARY_WEAPON_SLOT, PISTOL_SLOT };
		for (int slot : csdSlots)
		{
			CBasePlayerItem *pGun = m_pPlayer->m_rgpPlayerItems[slot];
			if (pGun && m_pPlayer->SwitchWeapon(pGun))
				return;
		}
#endif
"""
for name in ("hegrenade", "flashbang", "smokegrenade"):
    head = "else if (m_flReleaseThrow > 0)\n\t{\n\t\t// we've finished the throw, restart.\n\t\tm_flStartThrow = 0;\n"
    edit("wpn_shared/wpn_%s.cpp" % name, head, head + back)

# A single purchase equips what you bought (gun, pistol, anything). A rebuy or autobuy buys many things in a row,
# so it equips nothing along the way and ends on the primary weapon (or the pistol if there is none).
buy = "\tauto pEntity = pPlayer->GiveNamedItem(info->entityName);\n\tpPlayer->AddAccount(-info->cost, RT_PLAYER_BOUGHT_SOMETHING);\n"
edit("client.cpp", buy, buy + """
	CBasePlayerItem *pBought = static_cast<CBasePlayerItem *>(pEntity);
	if (pBought && pPlayer->m_pActiveItem != pBought && !g_csdBulkBuy && !pPlayer->m_bIsInRebuy)
		pPlayer->SwitchWeapon(pBought);
""")
edit("client.cpp", "LINK_HOOK_CHAIN(CBaseEntity *, BuyWeaponByWeaponID,",
     "bool g_csdBulkBuy = false;\n\nLINK_HOOK_CHAIN(CBaseEntity *, BuyWeaponByWeaponID,")

edit("player.cpp", "void CBasePlayer::AutoBuy()\n{\n", """extern bool g_csdBulkBuy;

static void CSD_EquipBest(CBasePlayer *pPlayer)
{
	const int slots[] = { PRIMARY_WEAPON_SLOT, PISTOL_SLOT };
	for (int slot : slots)
	{
		CBasePlayerItem *pGun = pPlayer->m_rgpPlayerItems[slot];
		if (pGun)
		{
			if (pPlayer->m_pActiveItem != pGun)
				pPlayer->SwitchWeapon(pGun);
			return;
		}
	}
}

void CBasePlayer::AutoBuy()
{
	const int csdMoney = m_iAccount;
	g_csdBulkBuy = true;
""")
tail_auto = "\tc = PickFlashKillWeaponString();\n\n\tif (c)\n\t{\n\t\tParseAutoBuyString(c, boughtPrimary, boughtSecondary);\n\t}\n\n\tif (TheTutor)\n"
edit("player.cpp", tail_auto, tail_auto.replace("\tif (TheTutor)\n",
     "\tg_csdBulkBuy = false;\n\tif (m_iAccount != csdMoney)\n\t\tCSD_EquipBest(this);\n\n\tif (TheTutor)\n"))
edit("player.cpp", "\tm_bIsInRebuy = true;\n", "\tconst int csdMoney = m_iAccount;\n\tm_bIsInRebuy = true;\n")
edit("player.cpp", "\tm_bIsInRebuy = false;\n\n\t// after we're done buying",
     "\tm_bIsInRebuy = false;\n\tif (m_iAccount != csdMoney)\n\t\tCSD_EquipBest(this);\n\n\t// after we're done buying")
print("ok auto switch")
