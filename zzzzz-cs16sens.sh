#!/bin/bash
# CS-Droid: touch aiming with the CS 1.6 mouse formula. The screen width counts as 1818 mouse
# counts, so the default sensitivity 3 still turns 120 degrees per screen width.
set -e
python3 - <<'PY'
p = "xash3d-fwgs/engine/client/input/in_touch.c"
s = open(p).read()
if "Touch_Cs16Look" not in s:
    def sub(a, b):
        global s
        assert s.count(a) == 1, a
        s = s.replace(a, b, 1)
    sub("Touch_CsdLook( m[2], m[3] );", "Touch_Cs16Look( m[2], m[3] );")
    sub("static void Touch_CsdLook( float dx, float dy );\n",
        "static void Touch_CsdLook( float dx, float dy );\nstatic void Touch_Cs16Look( float dx, float dy );\n")
    sub("static qboolean Touch_CsdEnabled( void )\n{", r'''// both dx and dy are fractions of the screen WIDTH: equal finger travel turns equally, as m_yaw = m_pitch
static void Touch_Cs16Look( float dx, float dy )
{
	convar_t *sensitivity = Cvar_FindVar( "sensitivity" );
	convar_t *ratio = Cvar_FindVar( "zoom_sensitivity_ratio" );
	convar_t *dfov = Cvar_FindVar( "default_fov" );
	float sens = sensitivity && sensitivity->value > 0.0f ? sensitivity->value : 3.0f;
	float def = dfov && dfov->value > 1.0f ? dfov->value : 90.0f;
	float fov = cl.local.scr_fov;

	if( touch_sensitivity.value > 0.0f )
		sens *= touch_sensitivity.value;

	if( fov > 1.0f && fov < def - 0.5f )
		sens *= ( fov / def ) * ( ratio && ratio->value > 0.0f ? ratio->value : 1.2f );

	if( IS_NAN( dx ) || IS_NAN( dy ))
		return;

	touch.yaw -= dx * 1818.0f * 0.022f * sens;
	touch.pitch += dy * 1818.0f * 0.022f * sens;
}

static qboolean Touch_CsdEnabled( void )
{''')
    open(p, "w").write(s)
print("cs 1.6 sensitivity added")
PY
