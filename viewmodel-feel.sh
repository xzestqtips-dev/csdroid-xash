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
    rep("// Quakeworld bob code,", r'''// CS-Droid: CS:GO-style viewmodel bob (the Source engine algorithm, CS:GO values)
static float g_csgoVBob, g_csgoLBob;

static void V_CalcCsgoBob( struct ref_params_s *pparams )
{
	static float bobtime, smoothSpeed;
	static cvar_t *cvCycle = NULL, *cvUp, *cvVert, *cvLat;

	if( !cvCycle )
	{
		cvCycle = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bobcycle" );
		cvUp = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bobup" );
		cvVert = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bobamt_vert" );
		cvLat = gEngfuncs.pfnGetCvarPointer( "cl_csgo_bobamt_lat" );
	}

	const float cycleLen = bound( 0.1f, cvCycle->value, 4.0f );
	const float up = bound( 0.05f, cvUp->value, 0.95f );

	float dt = pparams->frametime;
	if( dt <= 0.0f || dt > 0.25f )
	{
		g_csgoVBob = g_csgoLBob = 0.0f;
		return;
	}

	float speed = sqrt( pparams->simvel[0] * pparams->simvel[0] + pparams->simvel[1] * pparams->simvel[1] );
	if( speed > 320.0f ) speed = 320.0f;
	if( !pparams->onground ) speed = 0.0f;

	// ease in and out so stopping or jumping doesn't snap the weapon
	smoothSpeed += ( speed - smoothSpeed ) * min( 1.0f, dt * 12.0f );

	bobtime += dt * ( smoothSpeed / 320.0f );

	float cycle = bobtime - (int)( bobtime / cycleLen ) * cycleLen;
	cycle /= cycleLen;
	cycle = cycle < up ? M_PI * cycle / up : M_PI + M_PI * ( cycle - up ) / ( 1.0f - up );

	float v = smoothSpeed * 0.005f;
	v = v * 0.3f + v * 0.7f * sin( cycle );

	cycle = bobtime - (int)( bobtime / ( cycleLen * 2.0f )) * cycleLen * 2.0f;
	cycle /= cycleLen * 2.0f;
	cycle = cycle < up ? M_PI * cycle / up : M_PI + M_PI * ( cycle - up ) / ( 1.0f - up );

	float l = smoothSpeed * 0.005f;
	l = l * 0.3f + l * 0.7f * sin( cycle );

	// the amounts are relative to CS:GO's defaults, so the defaults give the base motion
	g_csgoVBob = bound( -7.0f, v, 4.0f ) * ( cvVert->value / 0.14f );
	g_csgoLBob = bound( -7.0f, l, 4.0f ) * ( cvLat->value / 0.33f );
}

// Quakeworld bob code,''')
    rep("\tbob = V_CalcBob ( pparams );\n",
        "\tbob = V_CalcBob ( pparams );\n"
        "\n"
        "\t// CS-Droid: CS:GO bob replaces the 1.6 head and gun bob\n"
        "\tstatic cvar_t *csgo_bob = gEngfuncs.pfnGetCvarPointer( \"cl_csgo_bob\" );\n"
        "\tconst bool useCsgoBob = csgo_bob && csgo_bob->value > 0.0f;\n"
        "\tif( useCsgoBob )\n"
        "\t{\n"
        "\t\tV_CalcCsgoBob( pparams );\n"
        "\t\tbob = 0.0f;\n"
        "\t}\n")
    rep("\t// pushing the view origin down off of the same X/Z plane",
        "\tif( useCsgoBob )\n"
        "\t{\n"
        "\t\tfor( i = 0; i < 3; i++ )\n"
        "\t\t\tview->origin[i] += g_csgoVBob * 0.1f * pparams->forward[i] + g_csgoLBob * 0.8f * pparams->right[i];\n"
        "\t\tview->origin[2] += g_csgoVBob * 0.1f;\n"
        "\t\tview->angles[ROLL]  += g_csgoVBob * 0.5f;\n"
        "\t\tview->angles[PITCH] -= g_csgoVBob * 0.4f;\n"
        "\t\tview->angles[YAW]   -= g_csgoLBob * 0.3f;\n"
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
    regs="".join('\n\tgEngfuncs.pfnRegisterVariable( "%s", "%s", FCVAR_ARCHIVE );'%(n,v) for n,v in [("cl_csgo_bob","0"),("cl_csgo_bobcycle","0.98"),("cl_csgo_bobup","0.5"),("cl_csgo_bobamt_vert","0.14"),("cl_csgo_bobamt_lat","0.33"),("cl_weaponsway","1"),("cl_weaponsway_amount","0.4")])
    rep('pfnRegisterVariable( "cl_weaponlag", "1", FCVAR_ARCHIVE );','pfnRegisterVariable( "cl_weaponlag", "1", FCVAR_ARCHIVE );'+regs)
    open(p,"w").write(s)
PY
grep -c "cl_weaponsway" cs16-client/cl_dll/view.cpp

python3 overlay/xash_res.py
python3 overlay/xash_res_parity.py

python3 overlay/xash_res_apk.py
python3 overlay/xash_res_landscape.py

python3 overlay/auto_overview.py
