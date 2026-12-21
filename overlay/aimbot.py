# Practice aimbot: csd_aimbot 1. It lives in the game SERVER, so it only works in a
# game hosted on this device, only for the host, and only aims at bots.
C = "cs16-client/"  # path to the client checkout
D = C + "3rdparty/ReGameDLL_CS/regamedll/dlls/"


CODE = r'''// CS-Droid practice aimbot (host only, bot targets only)
cvar_t csd_aimbot = { "csd_aimbot", "0", 0, 0.0f, nullptr };

static void CSD_Aimbot(CBasePlayer *me)
{
	static int target = 0;
	static float ready = 0.0f;

	if (me->entindex() != 1 || IS_DEDICATED_SERVER() || (me->pev->flags & FL_FAKECLIENT))
		return;

	if (csd_aimbot.value <= 0.0f || !me->IsAlive())
	{
		target = 0;
		return;
	}

	const Vector eyes = me->pev->origin + me->pev->view_ofs;
	CBasePlayer *best = nullptr;
	float bestDist = 1.0e9f;

	for (int i = 1; i <= gpGlobals->maxClients; i++)
	{
		CBasePlayer *p = UTIL_PlayerByIndex(i);

		if (!p || p == me || !(p->pev->flags & FL_FAKECLIENT) || !p->IsAlive())
			continue;

		if (CSGameRules()->PlayerRelationship(me, p) == GR_TEAMMATE)
			continue;

		const Vector head = p->pev->origin + p->pev->view_ofs;
		const Vector delta = head - eyes;

		// only enemies in front (90 degrees either side)
		UTIL_MakeVectors(me->pev->v_angle);
		if (DotProduct(delta, gpGlobals->v_forward) <= 0.0f)
			continue;

		TraceResult tr;
		UTIL_TraceLine(eyes, head, ignore_monsters, ignore_glass, me->edict(), &tr);
		if (tr.flFraction < 1.0f)
			continue;

		const float dist = delta.Length();
		if (dist < bestDist)
		{
			bestDist = dist;
			best = p;
		}
	}

	if (!best)
	{
		target = 0;
		return;
	}

	// reaction time before turning towards a new target
	if (best->entindex() != target)
	{
		target = best->entindex();
		ready = gpGlobals->time + RANDOM_FLOAT(0.4f, 0.6f);
	}

	if (gpGlobals->time < ready)
		return;

	const Vector ang = UTIL_VecToAngles(best->pev->origin + best->pev->view_ofs - eyes);

	// view pitch is positive downwards; take off recoil so shots stay on the head
	float pitch = -ang.x;
	if (pitch < -180.0f)
		pitch += 360.0f;
	pitch -= me->pev->punchangle.x;
	const float yaw = ang.y - me->pev->punchangle.y;

	float dp = pitch - me->pev->v_angle.x;
	float dy = yaw - me->pev->v_angle.y;
	while (dp > 180.0f) dp -= 360.0f;
	while (dp < -180.0f) dp += 360.0f;
	while (dy > 180.0f) dy -= 360.0f;
	while (dy < -180.0f) dy += 360.0f;

	// ease in: cover a share of the remaining angle each frame
	float k = gpGlobals->frametime * 20.0f;
	if (k > 1.0f)
		k = 1.0f;

	Vector view = me->pev->v_angle;
	view.x += dp * k;
	view.y += dy * k;
	view.z = 0.0f;

	me->pev->v_angle = view;
	me->pev->angles = view;
	me->pev->fixangle = 1;

	// auto fire once on the head, guns only
	CBasePlayerWeapon *gun = static_cast<CBasePlayerWeapon *>(me->m_pActiveItem);
	if (!gun || (gun->iItemSlot() != PRIMARY_WEAPON_SLOT && gun->iItemSlot() != PISTOL_SLOT))
		return;

	if (Q_fabs(dp * (1.0f - k)) > 2.0f || Q_fabs(dy * (1.0f - k)) > 2.0f)
		return;

	// pistols fire once per press, so let go after each shot
	if (gun->iItemSlot() == PISTOL_SLOT && gun->m_iShotsFired > 0)
		me->pev->button &= ~IN_ATTACK;
	else
		me->pev->button |= IN_ATTACK;
}

'''

p = D + "player.cpp"
s = open(p, newline="").read()
if "CSD_Aimbot" not in s:
    a = "void EXT_FUNC CBasePlayer::__API_HOOK(PreThink)()"
    i = s.index("LINK_HOOK_CLASS_VOID_CHAIN2(CBasePlayer, PreThink)")
    s = s[:i] + CODE.replace("\n", "\r\n") + s[i:]
    j = s.index("{", s.index(a)) + 1
    s = s[:j] + "\r\n\tCSD_Aimbot(this);\r\n" + s[j:]
    open(p, "w", newline="").write(s)

p = D + "game.cpp"
s = open(p, newline="").read()
if "csd_aimbot" not in s:
    a = "void EXT_FUNC GameDLLInit()"
    assert s.count(a) == 1
    s = s.replace(a, "extern cvar_t csd_aimbot;\r\n\r\n" + a)
    a = "CVAR_REGISTER(&friendlyfire);"
    assert s.count(a) == 1
    s = s.replace(a, a + "\r\n\tCVAR_REGISTER(&csd_aimbot);")
    open(p, "w", newline="").write(s)

