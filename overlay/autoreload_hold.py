# Keep holding fire on an empty magazine: start the reload (and its animation) instead of only clicking.
# Retail 1.6 clicks until you let go of fire or press reload, which on a touch screen looks like the
# reload animation never shows. Done in the server weapon code and in the client prediction, so the
# animation starts at once. Not used for shielded weapons, burst modes or weapons that never auto reload.
def edit(path, old, new):
    s = open(path, "rb").read()
    crlf = b"\r\n" in s
    old, new = [x.replace("\n", "\r\n" if crlf else "\n").encode() for x in (old, new)]
    if new in s:
        return
    if s.count(old) != 1:
        raise SystemExit("autoreload-hold: anchor not found in " + path)
    open(path, "wb").write(s.replace(old, new))

COND = """		if (m_iClip == 0 && iMaxClip() != WEAPON_NOCLIP && !m_fInReload && !(iFlags() & ITEM_FLAG_NOAUTORELOAD)
			&& m_pPlayer->m_rgAmmo[%s] > 0 && m_pPlayer->m_bCanShoot
			&& m_flFamasShoot == 0 && m_flGlock18Shoot == 0 && !(m_iWeaponState & WPNSTATE_SHIELD_DRAWN))
		{
			Reload();
			return;
		}

"""
head = "\t{\n"
a = "\telse if ((m_pPlayer->pev->button & IN_ATTACK) && CanAttack(m_flNextPrimaryAttack, UTIL_WeaponTimeBase(), UseDecrement()))\n"
edit("cs16-client/3rdparty/ReGameDLL_CS/regamedll/dlls/weapons.cpp", a + head, a + head + COND % "PrimaryAmmoIndex()")
b = "\telse if ((m_pPlayer->pev->button & IN_ATTACK) && m_flNextPrimaryAttack <= UTIL_WeaponTimeBase())\n"
edit("cs16-client/cl_dll/cs_wpn/cs_weapons.cpp", b + head, b + head + COND % "m_iPrimaryAmmoType")
print("ok autoreload hold")
