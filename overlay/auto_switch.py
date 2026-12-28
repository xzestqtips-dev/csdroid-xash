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

buy = "\tauto pEntity = pPlayer->GiveNamedItem(info->entityName);\n\tpPlayer->AddAccount(-info->cost, RT_PLAYER_BOUGHT_SOMETHING);\n"
edit("client.cpp", buy, buy + """
	CBasePlayerItem *pBought = static_cast<CBasePlayerItem *>(pEntity);
	// not during rebuy/autobuy, and a pistol or grenade never pulls you off a primary you are holding
	bool csdKeep = pPlayer->m_bIsInRebuy
		|| (pPlayer->m_pActiveItem && pPlayer->m_pActiveItem->iItemSlot() == PRIMARY_WEAPON_SLOT
			&& pBought && pBought->iItemSlot() != PRIMARY_WEAPON_SLOT);
	if (pBought && pPlayer->m_pActiveItem != pBought && !csdKeep)
		pPlayer->SwitchWeapon(pBought);
""")
print("ok auto switch")
