#!/usr/bin/env bash
# CS-Droid: black bars, resolution modes and menu, full-screen touch layer.
set -e

# ===== bars =====
# csd_bars 1 = keep the render size's aspect ratio (black bars), 0 = stretch.
# Applies at once; touch follows because it is normalised by the view size.
python3 - <<'PY'
import re
J = "xash3d-fwgs/android/app/src/main/java/su/xash/engine/XashActivity.java"
E = "xash3d-fwgs/engine/client/vid_common.c"

def sub(s, a, b):
    if s.count(a) != 1:
        raise SystemExit("bars: anchor not found: %r" % a[:60])
    return s.replace(a, b, 1)

s = open(J).read()
if "csd_bars" not in s:
    new = '''\tprivate void csdStretch() {
\t\tif (mSurface == null) return;
\t\tandroid.view.ViewGroup.LayoutParams p = mSurface.getLayoutParams();
\t\tif (p == null) return;
\t\tint w = android.view.ViewGroup.LayoutParams.MATCH_PARENT, h = w;
\t\tandroid.view.ViewParent pp = mSurface.getParent();
\t\tif (csdReqW > 0 && csdReqH > 0 && pp instanceof android.view.View
\t\t\t\t&& new File(getFilesDir(), "csd_bars").exists()) {
\t\t\tint pw = ((android.view.View) pp).getWidth(), ph = ((android.view.View) pp).getHeight();
\t\t\tif (pw > 0 && ph > 0) {
\t\t\t\tfloat k = Math.min(pw / (float) csdReqW, ph / (float) csdReqH);
\t\t\t\tw = Math.round(csdReqW * k);
\t\t\t\th = Math.round(csdReqH * k);
\t\t\t}
\t\t}
\t\tif (p.width == w && p.height == h) return;
\t\tp.width = w;
\t\tp.height = h;
\t\tif (p instanceof android.widget.RelativeLayout.LayoutParams)
\t\t\t((android.widget.RelativeLayout.LayoutParams) p).addRule(android.widget.RelativeLayout.CENTER_IN_PARENT);
\t\telse if (p instanceof android.widget.FrameLayout.LayoutParams)
\t\t\t((android.widget.FrameLayout.LayoutParams) p).gravity = android.view.Gravity.CENTER;
\t\tmSurface.setLayoutParams(p);
\t}

'''
    s, n = re.subn(r"\tprivate void csdStretch\(\) \{.*?(?=\t// CS-Droid: csdTouchSurface)", lambda m: new, s, flags=re.S)
    if n != 1:
        raise SystemExit("bars: csdStretch not found")
    s = sub(s, "if (pp instanceof android.view.View && (r - l) < ((android.view.View) pp).getWidth()) csdStretch();",
               "v.post(() -> csdStretch());")
    s = sub(s, "private void csdApplyResolution(int w, int h) {\n",
               '''private void csdApplyResolution(int w, int h) {
\t\tif (w == -1) { // csd_bars: h is 0 or 1
\t\t\tFile f = new File(getFilesDir(), "csd_bars");
\t\t\ttry {
\t\t\t\tif (h != 0) f.createNewFile(); else f.delete();
\t\t\t} catch (Exception e) { Log.e(TAG, "csd_bars", e); }
\t\t\trunOnUiThread(() -> csdStretch());
\t\t\treturn;
\t\t}
''')
    open(J, "w").write(s)

s = open(E).read()
if "CSD_Bars_f" not in s:
    s = sub(s, "static void CSD_SetRes_f( void )\n{", '''static void CSD_Bars_f( void )
{
\tif( Cmd_Argc() != 2 )
\t{
\t\tCon_Printf( S_USAGE "csd_bars <0|1>  (1 = black bars, 0 = stretch)\\n" );
\t\treturn;
\t}

\tAndroid_ApplyResolution( -1, Q_atoi( Cmd_Argv( 1 )) != 0 );
}

static void CSD_SetRes_f( void )
{''')
    a = 'Cmd_AddRestrictedCommand( "csd_setres",'
    s = sub(s, a, 'Cmd_AddRestrictedCommand( "csd_bars", CSD_Bars_f, "keep the aspect ratio with black bars" );\n\t' + a)
    open(E, "w").write(s)
print("ok bars")
PY

# ===== resmenu =====
# Drop-down of resolution modes on Options > Video > Video Modes, next to Width/Height.
python3 - <<'PY'
p = "cs16-client/3rdparty/mainui_cpp/menus/VideoModes.cpp"
s = open(p).read()

def sub(a, b):
    global s
    if s.count(a) != 1:
        raise SystemExit("resmenu: anchor not found: %r" % a[:60])
    s = s.replace(a, b, 1)

if "csdMode" not in s:
    sub('#include "Field.h"', '''#include "Field.h"

static const char *csdModeNames[] =
{
	"Custom W x H", "Full screen", "Scale 75%", "Scale 50%",
	"4:3 black bars", "5:4 black bars", "16:10 black bars", "16:9 black bars",
};
static const char *csdModeCmds[] =
{
	"", "csd_scheme full", "csd_scheme length 75", "csd_scheme length 50",
	"csd_scheme ratio 4 3", "csd_scheme ratio 5 4", "csd_scheme ratio 16 10", "csd_scheme ratio 16 9",
};''')
    sub("\tCMenuField customW;\n", "\tCMenuSpinControl csdMode;\n\tCMenuField customW;\n")
    sub("void CMenuVidModes::ApplyCustom()\n{\n", '''void CMenuVidModes::ApplyCustom()
{
	int mode = (int)csdMode.GetCurrentValue();

	if( mode > 0 )
	{
		snprintf( customMsg, sizeof( customMsg ), L( "The game will close and reopen with: %s. Continue?" ), csdModeNames[mode] );
		customMsgBox.Show();
		return;
	}

''')
    sub('\tEngFuncs::ClientCmdF( false, "csd_setres %i %i\\n", customApplyW, customApplyH );\n', '''	int mode = (int)csdMode.GetCurrentValue();

	if( mode > 0 )
		EngFuncs::ClientCmdF( false, "%s\\n", csdModeCmds[mode] );
	else
		EngFuncs::ClientCmdF( false, "csd_bars 0; csd_setres %i %i\\n", customApplyW, customApplyH );
''')
    # "Native resolution" must not be overridden by the drop-down
    sub("void CMenuVidModes::ApplyNative()\n{\n", "void CMenuVidModes::ApplyNative()\n{\n\tcsdMode.SetCurrentValue( 0.0f );\n")
    sub("\tcustomMsg[0] = 0;\n", '''	static CStringArrayModel csdModeModel( csdModeNames, V_ARRAYSIZE( csdModeNames ));
	csdMode.szName = L( "Resolution mode" );
	csdMode.Setup( &csdModeModel );
	csdMode.SetRect( 80, 620, 250, 32 );
	csdMode.SetCharSize( QM_SMALLFONT );
	customMsg[0] = 0;
''')
    sub("\tAddItem( customW );\n", "\tAddItem( csdMode );\n\tAddItem( customW );\n")
    open(p, "w").write(s)
print("ok resmenu")
PY

# ===== scheme =====
# The resolution modes of idTech4A++ (diii4a) as one command. Needs zzz-bars.sh.
python3 - <<'PY'
E = "xash3d-fwgs/engine/client/vid_common.c"

def sub(s, a, b):
    if s.count(a) != 1:
        raise SystemExit("scheme: anchor not found: %r" % a[:60])
    return s.replace(a, b, 1)

s = open(E).read()
if "CSD_Scheme_f" not in s:
    s = sub(s, "void VID_Init( void )\n{", r'''#if XASH_ANDROID
static void CSD_Scheme_f( void )
{
	int nw = Cvar_VariableInteger( "csd_native_w" ), nh = Cvar_VariableInteger( "csd_native_h" );
	const char *mode = Cmd_Argv( 1 );
	int w = 0, h = 0, bars = 0, argc = Cmd_Argc();

	if( nw <= 0 || nh <= 0 )
		return;

	if( argc == 2 && !Q_stricmp( mode, "full" ))
	{
		w = h = 0;
	}
	else if( argc == 3 && ( !Q_stricmp( mode, "length" ) || !Q_stricmp( mode, "area" )))
	{
		float k = Q_atof( Cmd_Argv( 2 )) / 100.0f;

		if( k <= 0.0f )
			k = 1.0f;
		if( !Q_stricmp( mode, "area" ))
			k = sqrt( k );
		w = (int)( nw * k );
		h = (int)( nh * k );
	}
	else if( argc == 4 && !Q_stricmp( mode, "custom" ))
	{
		w = Q_atoi( Cmd_Argv( 2 ));
		h = Q_atoi( Cmd_Argv( 3 ));
		if( w <= 0 && h <= 0 )
			w = h = 0;
		else if( w <= 0 )
			w = h * nw / nh;
		else if( h <= 0 )
			h = w * nh / nw;
	}
	else if( argc == 4 && !Q_stricmp( mode, "ratio" ))
	{
		int x = Q_atoi( Cmd_Argv( 2 )), y = Q_atoi( Cmd_Argv( 3 ));

		if( x <= 0 || y <= 0 )
			return;
		if( nw * y > nh * x )
		{
			h = nh;
			w = nh * x / y;
		}
		else
		{
			w = nw;
			h = nw * y / x;
		}
		bars = 1;
	}
	else
	{
		Con_Printf( S_USAGE "csd_scheme full | length <percent> | area <percent> | custom <w> <h> | ratio <x> <y>\n" );
		return;
	}

	if(( w || h ) && ( w < 320 || h < 200 ))
	{
		Con_Printf( S_ERROR "csd_scheme: %d x %d is below 320 x 200\n", w, h );
		return;
	}

	Con_Printf( "Render resolution %d x %d\n", w, h );
	Host_WriteConfig();
	Android_ApplyResolution( -1, bars );
	Android_ApplyResolution( w, h );
}
#endif

void VID_Init( void )
{''')
    a = 'Cmd_AddRestrictedCommand( "csd_setres",'
    s = sub(s, a, 'Cmd_AddRestrictedCommand( "csd_scheme", CSD_Scheme_f, "set the resolution mode and restart the app" );\n\t' + a)
    open(E, "w").write(s)
print("ok scheme")
PY

# ===== touch =====
cp overlay/java/CsdTouchView.java xash3d-fwgs/android/app/src/main/java/su/xash/engine/CsdTouchView.java
# Replaces the in-game touch controls with a full-screen Android layer (CsdTouchView).
# Gameplay buttons are entirely CsdTouchView's. The engine keeps only script menus, custom and
# client (spectator/MOTD) buttons. csd_overlay 0 = old controls.
python3 - <<'PY'
R = "xash3d-fwgs/"
J = R + "android/app/src/main/java/su/xash/engine/XashActivity.java"

def edit(path, a, b, mark):
    s = open(path).read()
    if mark in s:
        return
    if s.count(a) != 1:
        raise SystemExit("touch: anchor not found in %s: %r" % (path, a[:60]))
    open(path, "w").write(s.replace(a, b, 1))

A = R + "engine/platform/android/android.c"
edit(A, "\tjmethodID csdApplyRes;\n", "\tjmethodID csdApplyRes;\n\tjmethodID csdFrame;\n\tjmethodID csdMove;\n", "jmethodID csdFrame")
s = open(A).read()
if "Android_CsdFrame" not in s:
    a = 'jni.csdApplyRes = (*jni.env)->GetMethodID( jni.env, jni.actcls, "csdApplyResolution", "(II)V" );'
    assert a in s
    s = s.replace(a, a + '''
\tjni.csdFrame = (*jni.env)->GetMethodID( jni.env, jni.actcls, "csdFrame", "(ZLjava/lang/String;)Ljava/lang/String;" );
\tjni.csdMove = (*jni.env)->GetMethodID( jni.env, jni.actcls, "csdMove", "()[F" );''', 1)
    s += r'''
void Android_CsdFrame( int ingame, const char *layout )
{
	jstring str, in = NULL;
	const char *c;

	if( !jni.env || !jni.csdFrame )
		return;

	if( layout )
		in = (*jni.env)->NewStringUTF( jni.env, layout );
	str = (jstring)(*jni.env)->CallObjectMethod( jni.env, jni.activity, jni.csdFrame, (jboolean)ingame, in );
	if( in )
		(*jni.env)->DeleteLocalRef( jni.env, in );
	if( !str )
		return;

	c = (*jni.env)->GetStringUTFChars( jni.env, str, NULL );
	if( c )
	{
		Touch_CsdInput( c );
		(*jni.env)->ReleaseStringUTFChars( jni.env, str, c );
	}
	(*jni.env)->DeleteLocalRef( jni.env, str );
}

int Android_CsdMove( float out[4] )
{
	jfloatArray a;

	if( !jni.env || !jni.csdMove )
		return 0;

	a = (jfloatArray)(*jni.env)->CallObjectMethod( jni.env, jni.activity, jni.csdMove );
	if( !a )
		return 0;

	(*jni.env)->GetFloatArrayRegion( jni.env, a, 0, 4, out );
	(*jni.env)->DeleteLocalRef( jni.env, a );
	return 1;
}
'''
    open(A, "w").write(s)

edit(R + "engine/platform/platform.h", "void Android_ApplyResolution( int w, int h );",
     "void Android_ApplyResolution( int w, int h );\nvoid Android_CsdFrame( int ingame, const char *layout );\nvoid Touch_CsdInput( const char *events );\nint Android_CsdMove( float out[4] );", "Android_CsdFrame")

T = R + "engine/client/input/in_touch.c"
s = open(T).read()
if "csd_overlay" not in s:
    def sub(a, b):
        global s
        if s.count(a) != 1:
            raise SystemExit("touch: anchor not found: %r" % a[:60])
        s = s.replace(a, b, 1)
    # look maths (sensitivity and zoom scaling) shared by both control sets
    a = s.index("\t\t// CS-Droid: CS 1.6 style sensitivity\n")
    end = "\t\ttouch.pitch += dy * touch_pitch.value * sens;\n"
    b = s.index(end, a) + len(end)
    block = s[a:b]
    s = s[:a] + "\t\tTouch_CsdLook( dx, dy );\n" + s[b:]
    sub("static CVAR_DEFINE( touch_emulate", "static CVAR_DEFINE_AUTO( csd_overlay, \"1\", FCVAR_ARCHIVE, \"full-screen Android touch controls\" );\nstatic void Touch_CsdLook( float dx, float dy );\nstatic qboolean Touch_CsdActive( void );\nstatic qboolean Touch_CsdEnabled( void );\nstatic qboolean Touch_CsdOwned( const touch_button_t *b );\nstatic CVAR_DEFINE( touch_emulate")
    sub("Cvar_RegisterVariable( &touch_sensitivity );", "Cvar_RegisterVariable( &touch_sensitivity );\n\tCvar_RegisterVariable( &csd_overlay );")
    sub("void Touch_GetMove( float *forward, float *side, float *pitch, float *yaw )\n{\n",
        '''static void Touch_CsdLook( float dx, float dy )
{
''' + block + '''}

static qboolean Touch_CsdEnabled( void )
{
#if XASH_ANDROID
	return csd_overlay.value && touch_enable.value;
#else
	return false;
#endif
}

static qboolean Touch_CsdActive( void )
{
#if XASH_ANDROID
	// off while the engine's own editor is open, so it can be seen and used
	return Touch_CsdEnabled( ) && cls.key_dest == key_game && cls.state == ca_active
		&& !touch.clientonly && touch.state == state_none;
#else
	return false;
#endif
}

// buttons CsdTouchView implements itself; keep in step with its table
static qboolean Touch_CsdOwned( const touch_button_t *b )
{
	static const char *const csdOwned[] =
	{
		"move", "look", "touch_edit", "jump", "walk", "score", "attack2", "use", "reload", "say", "say2",
		"change_team", "flight", "plus_nvg", "minus_nvg", "nightvision", "w1", "w2", "w3", "w4", "w5",
		"buy", "drop", "light", "cancelselect", "invprev", "invnext", "radio", "spraypaint", "attack",
		"duck", "chat", "duck_sw", "show_numbers", "cmd", "bots", "say_up", "say_down", "exit", "numbers",
	};

	if( !Touch_CsdEnabled( ) || FBitSet( b->flags, TOUCH_FL_CLIENT ))
		return false;

	for( int i = 0; i < ARRAYSIZE( csdOwned ); i++ )
	{
		if( !Q_strcmp( b->name, csdOwned[i] ))
			return true;
	}

	return false;
}

// console commands from the Android layer (a fixed set built into CsdTouchView)
void Touch_CsdInput( const char *commands )
{
	Cbuf_AddText( commands );
}

void Touch_CsdFrame( void )
{
#if XASH_ANDROID
	static char state[8192], last[8192];
	qboolean active = Touch_CsdActive( ), changed = false;

	if( active )
	{
		size_t len = Q_snprintf( state, sizeof( state ), "%f\\t%f\\n", touch_forwardzone.value, touch_sidezone.value );
		float ww = Cvar_VariableValue( "width" ), wh = Cvar_VariableValue( "height" );
		float ox = 0.0f, oy = 0.0f, sx = 1.0f, sy = 1.0f;

		// csd_stretch 0: the picture is centred inside the window
		if( csd_stretch.value <= 0.0f && ww > 0 && wh > 0 && refState.width > 0 && refState.height > 0 )
		{
			float scale;

			if( ref.rotation & 1 )
			{
				float t = ww;
				ww = wh;
				wh = t;
			}

			scale = Q_min( ww / refState.width, wh / refState.height );
			sx = refState.width * scale / ww;
			sy = refState.height * scale / wh;
			ox = ( 1.0f - sx ) * 0.5f;
			oy = ( 1.0f - sy ) * 0.5f;
		}

		// the old layout (touch.cfg): position, size and visibility of the buttons the layer draws
		for( touch_button_t *b = touch.list_user.first; b && len < sizeof( state ) - 100; b = b->next )
		{
			const char *name = b->type == touch_move ? "move" : b->name;
			float x1, y1, x2, y2;

			if( FBitSet( b->flags, TOUCH_FL_CLIENT ) || b->type == touch_look )
				continue;
			if( b->type != touch_move && !Touch_CsdOwned( b ))
				continue;

			x1 = ox + sx * ( touch.view_x + b->x1 * SCRN_WIDTH( 1 )) / Q_max( refState.width, 1 );
			x2 = ox + sx * ( touch.view_x + b->x2 * SCRN_WIDTH( 1 )) / Q_max( refState.width, 1 );
			y1 = oy + sy * ( touch.view_y + b->y1 * SCRN_HEIGHT( 1 )) / Q_max( refState.height, 1 );
			y2 = oy + sy * ( touch.view_y + b->y2 * SCRN_HEIGHT( 1 )) / Q_max( refState.height, 1 );
			len += Q_snprintf( state + len, sizeof( state ) - len, "%s\\t%f\\t%f\\t%f\\t%f\\t%d\\n",
				name, x1, y1, x2, y2, FBitSet( b->flags, TOUCH_FL_HIDE ) ? 1 : 0 );
		}

		// tell the layer where the remaining engine buttons are
		for( touch_button_t *b = touch.list_user.first; b && len < sizeof( state ) - 100; b = b->next )
		{
			float x1, y1, x2, y2;

			if( !Touch_IsVisible( b ) || b->type == touch_move || b->type == touch_look )
				continue;

			x1 = ox + sx * ( touch.view_x + b->x1 * SCRN_WIDTH( 1 )) / Q_max( refState.width, 1 );
			x2 = ox + sx * ( touch.view_x + b->x2 * SCRN_WIDTH( 1 )) / Q_max( refState.width, 1 );
			y1 = oy + sy * ( touch.view_y + b->y1 * SCRN_HEIGHT( 1 )) / Q_max( refState.height, 1 );
			y2 = oy + sy * ( touch.view_y + b->y2 * SCRN_HEIGHT( 1 )) / Q_max( refState.height, 1 );
			len += Q_snprintf( state + len, sizeof( state ) - len, "%f\\t%f\\t%f\\t%f\\n", x1, y1, x2, y2 );
		}

		if( Q_strcmp( state, last ))
		{
			Q_strncpy( last, state, sizeof( last ));
			changed = true;
		}
	}
	else last[0] = 0;

	Android_CsdFrame( active, changed ? state : NULL );
#endif
}

void Touch_GetMove( float *forward, float *side, float *pitch, float *yaw )
{
#if XASH_ANDROID
	float m[4];

	if( Touch_CsdActive( ) && Android_CsdMove( m ))
	{
		*forward += m[0];
		*side += m[1];
		Touch_CsdLook( m[2], m[3] );
	}
#endif
''')
    sub("static qboolean Touch_IsVisible( touch_button_t *button )\n{\n",
        "static qboolean Touch_IsVisible( touch_button_t *button )\n{\n\tif( Touch_CsdOwned( button ))\n\t\treturn false; // CsdTouchView has its own\n\n")
    sub("touch.state != state_none || cls.key_dest != key_game || cls.state != ca_active",
        "Touch_CsdEnabled( ) || touch.state != state_none || cls.key_dest != key_game || cls.state != ca_active")
    if '#include "platform/platform.h"' not in s:
        sub('#include "client.h"\n', '#include "client.h"\n#include "platform/platform.h"\n')
    open(T, "w").write(s)

edit(R + "engine/client/input/input.c", "void Host_InputFrame( void )\n{\n",
     "void Touch_CsdFrame( void );\n\nvoid Host_InputFrame( void )\n{\n\tTouch_CsdFrame();\n", "Touch_CsdFrame")

edit(J, "\tprivate static int csdReqW, csdReqH;\n",
'''\tprivate CsdTouchView csdTouch;
\tprivate boolean csdInGame;

\t// called by the engine once per frame
\tprivate String csdFrame(boolean inGame, String layout) {
\t\tif (inGame != csdInGame) {
\t\t\tcsdInGame = inGame;
\t\t\trunOnUiThread(() -> {
\t\t\t\tif (csdTouch == null) return;
\t\t\t\tif (!inGame) csdTouch.releaseAll();
\t\t\t\tcsdTouch.setVisibility(inGame ? View.VISIBLE : View.GONE);
\t\t\t});
\t\t}
\t\tif (layout != null)\n\t\t\trunOnUiThread(() -> { if (csdTouch != null) csdTouch.setEngineState(layout); });\n\t\treturn csdTouch == null ? null : csdTouch.takeCommands();
\t}

\t// a finger on an engine menu button: screen pixels to fractions of the game surface
\tprivate void csdPass(int dev, int finger, int action, float x, float y, float p) {
\t\tif (mSurface == null || mSurface.getWidth() <= 0 || mSurface.getHeight() <= 0) return;
\t\tint[] at = new int[2];
\t\tmSurface.getLocationOnScreen(at);
\t\tcsdSendTouch(dev, finger, action, (x - at[0]) / mSurface.getWidth(), (y - at[1]) / mSurface.getHeight(), p);
\t}

\tprivate float[] csdMove() {
\t\treturn csdTouch == null ? null : csdTouch.takeMove();
\t}

\tprivate static int csdReqW, csdReqH;
''', "CsdTouchView csdTouch")
edit(J, "\t\tSoftKeyboardPan.assistActivity(this);\n",
     "\t\tSoftKeyboardPan.assistActivity(this);\n\n\t\tcsdTouch = new CsdTouchView(this, this::csdPass);\n\t\tcsdTouch.setVisibility(View.GONE);\n\t\taddContentView(csdTouch, new android.view.ViewGroup.LayoutParams(-1, -1));\n",
     "new CsdTouchView")
print("ok touch")
PY
