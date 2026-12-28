#!/usr/bin/env bash
# Viewmodel feel: CS:GO-style bob (cl_csgo_bob) + weapon sway (cl_weaponsway) + weapon lag on by default.
# Run after goldclient-features.sh.
set -euo pipefail
python3 - <<'PY'
p="cs16-client/cl_dll/view.cpp"
s=open(p).read()
if "cl_csgo_bob" not in s:
    def rep(a,b):
        global s
        assert s.count(a)==1,a[:70]
        s=s.replace(a,b,1)
    rep("// Quakeworld bob code,", r'''// CS-Droid: CS:GO and CS2 viewmodel bob. cl_csgo_bob 1 = CS:GO, 2 = CS2.
// CS:GO uses the Source engine bob (speed ramps up at 320 units/s, the cycle runs on distance
// covered, vertical and lateral bob feed origin and angles the way Source does). CS2 is the
// animation-driven feel: smooth sine sway, an eased run pose, a little idle breathing.
typedef struct { float fwd, right, up, pitch, yaw, roll; } csbob_t;
static csbob_t g_csbob;

static float CsBob_Cycle( float t, float len, float up )
{
	float c = t - (int)( t / len ) * len;
	c /= len;
	return c < up ? M_PI * c / up : M_PI + M_PI * ( c - up ) / ( 1.0f - up );
}

static void V_CalcCsBob( struct ref_params_s *pparams, int mode )
{
	static float bobtime, speedS, phase;
	static cvar_t *cvCycle = NULL, *cvUp, *cvVert, *cvLat, *cvLower, *cvScale, *cvScale2;

	if( !cvCycle )
	{
		cvCycle = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bobcycle" );
		cvUp = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bobup" );
		cvVert = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bobamt_vert" );
		cvLat = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bobamt_lat" );
		cvLower = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bob_lower" );
		cvScale = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bob_scale" );
		cvScale2 = gEngfuncs.pfnGetCvarPointer( "cl_cs2_bob_scale" );
	}

	memset( &g_csbob, 0, sizeof( g_csbob ));

	const float dt = pparams->frametime;
	if( dt <= 0.0f || dt > 0.25f || pparams->health <= 0 )
		return;

	float speed = sqrt( pparams->simvel[0] * pparams->simvel[0] + pparams->simvel[1] * pparams->simvel[1] );
	if( speed > 320.0f ) speed = 320.0f;
	if( !pparams->onground ) speed = 0.0f;

	if( mode == 1 )
	{
		const float cycleLen = bound( 0.1f, cvCycle->value, 4.0f );
		const float up = bound( 0.05f, cvUp->value, 0.95f );

		// Source: the speed that drives the bob may only change by 320 units per second,
		// so it builds up over about 3/4 of a second after you start moving
		const float maxDelta = 320.0f * dt;
		speedS = bound( speedS - maxDelta, speed, speedS + maxDelta );

		bobtime += dt * speedS / 320.0f;

		float vb = speedS * 0.005f;
		vb = vb * 0.3f + vb * 0.7f * sin( CsBob_Cycle( bobtime, cycleLen, up ));
		float lb = speedS * 0.005f;
		lb = lb * 0.3f + lb * 0.7f * sin( CsBob_Cycle( bobtime, cycleLen * 2.0f, up ));

		const float k = cvScale->value;
		vb = bound( -7.0f, vb, 4.0f ) * ( cvVert->value / 0.14f ) * k;
		lb = bound( -7.0f, lb, 4.0f ) * ( cvLat->value / 0.33f ) * k;

		// the same terms the Source viewmodel bob uses
		g_csbob.fwd = vb * 0.1f;
		g_csbob.up = vb * 0.1f;
		g_csbob.right = lb * 0.8f;
		g_csbob.roll = vb * 0.5f;
		g_csbob.pitch = -vb * 0.4f;
		g_csbob.yaw = -lb * 0.3f;

		// cl_bob_lower_amt: the weapon is pulled in and down while you run
		const float frac = bound( 0.0f, speedS / 250.0f, 1.0f );
		g_csbob.fwd -= cvLower->value * 0.04f * frac;
		g_csbob.up -= cvLower->value * 0.05f * frac;
	}
	else
	{
		// CS2: eased speed, smooth sine sway, run pose, idle breathing
		speedS += ( speed - speedS ) * ( 1.0f - exp( -dt * 7.0f ));

		const float frac = bound( 0.0f, speedS / 250.0f, 1.2f );
		const float k = cvScale2->value;

		phase += dt * ( 2.0f * M_PI * 1.45f ) * frac;

		const float s1 = sin( phase ), s2 = sin( phase * 2.0f );
		const float e = bound( 0.0f, frac, 1.0f ) * bound( 0.0f, frac, 1.0f ) * ( 3.0f - 2.0f * bound( 0.0f, frac, 1.0f ));
		const float idle = 1.0f - bound( 0.0f, frac * 3.0f, 1.0f );

		g_csbob.right = s1 * 0.8f * frac * k;
		g_csbob.up = s2 * 0.28f * frac * k;
		g_csbob.fwd = -0.15f * ( 1.0f + s2 ) * frac * k;
		g_csbob.roll = s1 * 1.0f * frac * k;
		g_csbob.pitch = s2 * 0.45f * frac * k;
		g_csbob.yaw = -s1 * 0.5f * frac * k;

		// run pose
		g_csbob.up -= 0.9f * e;
		g_csbob.fwd -= 0.5f * e;
		g_csbob.pitch += 1.2f * e;

		g_csbob.up += sin( pparams->time * 1.15f ) * 0.10f * idle;
		g_csbob.right += sin( pparams->time * 0.8f ) * 0.07f * idle;
		g_csbob.pitch += sin( pparams->time * 1.15f ) * 0.08f * idle;
	}
}

// Quakeworld bob code,''')
    rep("\tbob = V_CalcBob ( pparams );\n",
        "\tbob = V_CalcBob ( pparams );\n"
        "\n"
        "\t// CS-Droid: CS:GO / CS2 bob replaces the 1.6 head and gun bob\n"
        "\tstatic cvar_t *csgo_bob = gEngfuncs.pfnGetCvarPointer( \"cl_csgo_bob\" );\n"
        "\tconst bool useCsgoBob = csgo_bob && csgo_bob->value > 0.0f;\n"
        "\tif( useCsgoBob )\n"
        "\t{\n"
        "\t\tV_CalcCsBob( pparams, (int)csgo_bob->value );\n"
        "\t\tbob = 0.0f;\n"
        "\t}\n")
    rep("\t// pushing the view origin down off of the same X/Z plane",
        "\tif( useCsgoBob )\n"
        "\t{\n"
        "\t\tfor( i = 0; i < 3; i++ )\n"
        "\t\t\tview->origin[i] += g_csbob.fwd * pparams->forward[i] + g_csbob.right * pparams->right[i] + g_csbob.up * pparams->up[i];\n"
        "\t\tview->angles[ROLL]  += g_csbob.roll;\n"
        "\t\tview->angles[PITCH] += g_csbob.pitch;\n"
        "\t\tview->angles[YAW]   += g_csbob.yaw;\n"
        "\t}\n"
        "\n"
        "\t// pushing the view origin down off of the same X/Z plane")
    open(p,"w").write(s)
PY
grep -c cl_csgo_bob cs16-client/cl_dll/view.cpp
python3 - <<'PY'
p="cs16-client/cl_dll/view.cpp"
s=open(p).read()
if "cl_weaponsway" not in s:
    def rep(a,b):
        global s
        assert s.count(a)==1,a[:70]
        s=s.replace(a,b,1)
    rep("void V_CalcViewModelLag( ref_params_t *pparams, Vector &origin, Vector &angles )\n{", r'''// CS-Droid: weapon sway. Turning the camera makes the weapon drift the other way and tilt,
// then settle back. Independent of the bob style.
static void V_CalcViewModelSway( ref_params_t *pparams, Vector &origin, Vector &angles )
{
	static cvar_t *cvOn = NULL, *cvAmount;
	static float lastYaw, lastPitch, velYaw, velPitch;
	static bool first = true;

	if( !cvOn )
	{
		cvOn = gEngfuncs.pfnGetCvarPointer( "cl_weaponsway" );
		cvAmount = gEngfuncs.pfnGetCvarPointer( "cl_weaponsway_amount" );
	}

	const float dt = pparams->frametime;
	const float yaw = pparams->cl_viewangles[YAW], pitch = pparams->cl_viewangles[PITCH];

	if( dt <= 0.0f || dt > 0.25f || first )
	{
		lastYaw = yaw;
		lastPitch = pitch;
		velYaw = velPitch = 0.0f;
		first = false;
		return;
	}

	float dy = yaw - lastYaw, dp = pitch - lastPitch;
	lastYaw = yaw;
	lastPitch = pitch;
	if( dy > 180.0f ) dy -= 360.0f; else if( dy < -180.0f ) dy += 360.0f;
	if( dp > 180.0f ) dp -= 360.0f; else if( dp < -180.0f ) dp += 360.0f;

	// degrees per second, smoothed so it eases in and settles back
	const float k = min( 1.0f, dt * 12.0f );
	velYaw += ( bound( -720.0f, dy / dt, 720.0f ) - velYaw ) * k;
	velPitch += ( bound( -720.0f, dp / dt, 720.0f ) - velPitch ) * k;

	if( !cvOn->value )
		return;

	const float a = cvAmount->value;
	Vector forward, right, up;
	AngleVectors( angles, forward, right, up );

	origin = origin + right * ( velYaw * 0.0035f * a ) + up * ( velPitch * 0.0035f * a );
	angles[YAW]   -= velYaw * 0.004f * a;
	angles[PITCH] += velPitch * 0.004f * a;
	angles[ROLL]  += velYaw * 0.008f * a;
}

void V_CalcViewModelLag( ref_params_t *pparams, Vector &origin, Vector &angles )
{''')
    rep("\tV_CalcViewModelLag( pparams, view->origin, view->angles );\n",
        "\tV_CalcViewModelLag( pparams, view->origin, view->angles );\n\tV_CalcViewModelSway( pparams, view->origin, view->angles );\n")
    # weapon lag on by default
    rep('pfnRegisterVariable( "cl_weaponlag", "0", FCVAR_ARCHIVE )','pfnRegisterVariable( "cl_weaponlag", "1", FCVAR_ARCHIVE )')
    # Register every setting here, at client start. Registering one later (after config.cfg has
    # been run) resets it to its default, which is why a saved "off" came back as "on".
    regs="".join('\n\tgEngfuncs.pfnRegisterVariable( "%s", "%s", FCVAR_ARCHIVE );'%(n,v) for n,v in [("cl_csgo_bob","0"),("cl_csgo_bobcycle","0.98"),("cl_csgo_bobup","0.5"),("cl_csgo_bobamt_vert","0.14"),("cl_csgo_bobamt_lat","0.33"),("cl_csgo_bob_lower","21"),("cl_csgo_bob_scale","2.5"),("cl_cs2_bob_scale","1"),("cl_weaponsway","1"),("cl_weaponsway_amount","0.4")])
    rep('pfnRegisterVariable( "cl_weaponlag", "1", FCVAR_ARCHIVE );','pfnRegisterVariable( "cl_weaponlag", "1", FCVAR_ARCHIVE );'+regs)
    open(p,"w").write(s)
PY
grep -c "cl_weaponsway" cs16-client/cl_dll/view.cpp

python3 overlay/xash_res.py
python3 overlay/xash_res_parity.py

python3 overlay/xash_res_apk.py
python3 overlay/xash_res_landscape.py

python3 overlay/auto_overview.py
