# Practice aimbot: csd_aimbot 1. It lives in the game SERVER, so it only works in a
# game hosted on this device, only for the host, and only aims at bots.
C = "cs16-client/"  # path to the client checkout
D = C + "3rdparty/ReGameDLL_CS/regamedll/dlls/"


CODE = r'''// CS-Droid practice aimbot (host only, bot targets only)
cvar_t csd_aimbot = { "csd_aimbot", "0", 0, 0.0f, nullptr };

// head bone of the player model, or an estimate if the bone looks wrong
static Vector CSD_HeadPos(CBasePlayer *p)
{
	Vector bone, ang;
	GET_BONE_POSITION(p->edict(), 8, bone, ang);
	bone.z += 3.0f;

	const float up = bone.z - p->pev->origin.z;
	if ((bone - p->pev->origin).Length2D() < 24.0f && up > 8.0f && up < 40.0f)
		return bone;

	return p->pev->origin + Vector(0, 0, (p->pev->flags & FL_DUCKING) ? 14.0f : 27.0f);
}

static void CSD_Aimbot(CBasePlayer *me)
{
	static Vector aim;
	static float lastHealth = 0.0f, hurtUntil = 0.0f;
	static int hurtBy = 0;
	static int target = 0;
	static float ready = 0.0f;

	if (me->entindex() != 1 || IS_DEDICATED_SERVER() || (me->pev->flags & FL_FAKECLIENT))
		return;

	if (csd_aimbot.value <= 0.0f || !me->IsAlive())
	{
		target = 0;
		hurtBy = 0;
		lastHealth = 0.0f;
		return;
	}

	// remember which enemy bot just damaged us
	if (me->pev->health < lastHealth && me->pev->dmg_inflictor)
	{
		CBaseEntity *from = CBaseEntity::Instance(me->pev->dmg_inflictor);
		if (from && from->IsPlayer() && (from->pev->flags & FL_FAKECLIENT)
			&& CSGameRules()->PlayerRelationship(me, static_cast<CBasePlayer *>(from)) != GR_TEAMMATE)
		{
			hurtBy = from->entindex();
			hurtUntil = gpGlobals->time + 2.0f;
		}
	}
	lastHealth = me->pev->health;

	// an empty gun reloads, instead of holding the trigger
	CBasePlayerWeapon *gun = static_cast<CBasePlayerWeapon *>(me->m_pActiveItem);
	if (gun && gun->iItemSlot() != PRIMARY_WEAPON_SLOT && gun->iItemSlot() != PISTOL_SLOT)
		gun = nullptr;

	if (gun && gun->m_iClip == 0)
	{
		me->pev->button &= ~IN_ATTACK;
		me->pev->button |= IN_RELOAD;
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

		const Vector head = CSD_HeadPos(p);
		const Vector delta = head - eyes;

		// only enemies in front (90 degrees either side)
		UTIL_MakeVectors(me->pev->v_angle);
		if (DotProduct(delta, gpGlobals->v_forward) <= 0.0f && i != hurtBy)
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

	// nobody visible: turn towards whoever damaged us, without shooting
	const bool visible = best != nullptr;
	if (!best && hurtBy && gpGlobals->time < hurtUntil)
	{
		best = UTIL_PlayerByIndex(hurtBy);
		if (best && !best->IsAlive())
			best = nullptr;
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
		aim = me->pev->v_angle;
	}

	if (gpGlobals->time < ready)
	{
		aim = me->pev->v_angle;
		return;
	}

	const Vector ang = UTIL_VecToAngles(CSD_HeadPos(best) - eyes);

	// view pitch is positive downwards; take off recoil so shots stay on the head
	float pitch = -ang.x;
	if (pitch < -180.0f)
		pitch += 360.0f;
	pitch -= me->pev->punchangle.x;
	const float yaw = ang.y - me->pev->punchangle.y;

	float dp = pitch - aim.x;
	float dy = yaw - aim.y;
	while (dp > 180.0f) dp -= 360.0f;
	while (dp < -180.0f) dp += 360.0f;
	while (dy > 180.0f) dy -= 360.0f;
	while (dy < -180.0f) dy += 360.0f;

	// turn quickly, then lock exactly on the head
	float k = gpGlobals->frametime * 20.0f;
	if (k > 1.0f || (Q_fabs(dp) < 5.0f && Q_fabs(dy) < 5.0f))
		k = 1.0f;

	aim.x += dp * k;
	aim.y += dy * k;
	aim.z = 0.0f;
	const Vector view = aim;

	me->pev->v_angle = view;
	me->pev->angles = view;
	me->pev->fixangle = 1;

	// auto fire once locked on a visible head
	if (!visible || !gun || gun->m_iClip == 0 || k < 1.0f)
		return;

	// short bursts so recoil and spread can settle: single shots for pistols and
	// long range, three rounds up close
	static float pauseUntil = 0.0f;
	static int burstClip = -1;

	if (gpGlobals->time < pauseUntil)
	{
		me->pev->button &= ~IN_ATTACK;
		return;
	}

	const float range = (best->pev->origin - me->pev->origin).Length();
	const int burst = (gun->iItemSlot() == PISTOL_SLOT || range > 900.0f) ? 1 : 3;

	if (burstClip < gun->m_iClip || burstClip - gun->m_iClip > burst)
		burstClip = gun->m_iClip; // new burst, reload or another gun

	if (burstClip - gun->m_iClip >= burst)
	{
		me->pev->button &= ~IN_ATTACK;
		pauseUntil = gpGlobals->time + 0.35f;
		burstClip = -1;
		return;
	}

	me->pev->button |= IN_ATTACK;
}

'''

p = D + "player.cpp"
s = open(p, newline="").read()
if "CSD_Aimbot" not in s:
    a = "void EXT_FUNC CBasePlayer::__API_HOOK(PostThink)()"
    i = s.index("LINK_HOOK_CLASS_VOID_CHAIN2(CBasePlayer, PostThink)")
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

