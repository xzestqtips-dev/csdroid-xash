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

		// the old layout (touch.cfg). Raw screen fractions and the shape factor only, nothing
		// from the render size: the layer turns them into real screen pixels itself
		for( touch_button_t *b = touch.list_user.first; b && len < sizeof( state ) - 100; b = b->next )
		{
			const char *name = b->type == touch_move ? "move" : b->name;

			if( FBitSet( b->flags, TOUCH_FL_CLIENT ) || b->type == touch_look )
				continue;
			if( b->type != touch_move && !Touch_CsdOwned( b ))
				continue;

			len += Q_snprintf( state + len, sizeof( state ) - len, "%s\\t%f\\t%f\\t%f\\t%f\\t%d\\t%f\\n",
				name, b->x1, b->y1, b->x2, b->y2, FBitSet( b->flags, TOUCH_FL_HIDE ) ? 1 : 0, b->aspect );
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
     "\t\tSoftKeyboardPan.assistActivity(this);\n\n\t\tcsdTouch = new CsdTouchView(this, this::csdPass);\n\t\tcsdTouch.game = mSurface;\n\t\tcsdTouch.setVisibility(View.GONE);\n\t\taddContentView(csdTouch, new android.view.ViewGroup.LayoutParams(-1, -1));\n",
     "new CsdTouchView")
print("ok touch")
PY

# ===== teaminfo =====
# CS2-style teammate name, guns, grenades, C4 / kit over heads.
# The server (your build, when hosting) sends teammates' inventory and position.
# hud_teamequipment 0 = off, 1 = first 20 s after spawn, 2 = always
python3 - <<'PY'
C = "cs16-client/cl_dll/"
D = "cs16-client/3rdparty/ReGameDLL_CS/regamedll/dlls/"

def edit(path, a, b, mark):
    s = open(path, errors="surrogateescape").read()
    if mark in s:
        return
    if s.count(a) != 1:
        raise SystemExit("teaminfo: anchor not found in %s: %r" % (path, a[:60]))
    open(path, "w", errors="surrogateescape").write(s.replace(a, b, 1))

# server
hook = "void EXT_FUNC CBasePlayer::__API_HOOK(UpdateClientData)()\n{\n"
edit(D + "player.cpp", hook, r"""int gmsgCsdInv = 0;

// what each living teammate carries, twice a second
static void CSD_SendTeamInv(CBasePlayer *pTo)
{
	static float next[MAX_CLIENTS + 1];
	const int to = pTo->entindex();

	if (!gmsgCsdInv || pTo->IsBot() || (next[to] > gpGlobals->time && next[to] < gpGlobals->time + 1.0f))
		return;

	next[to] = gpGlobals->time + 0.5f;

	for (int i = 1; i <= gpGlobals->maxClients; i++)
	{
		CBasePlayer *pMate = UTIL_PlayerByIndex(i);

		if (!pMate || pMate == pTo || pMate->m_iTeam != pTo->m_iTeam || !pMate->IsAlive())
			continue;

		MESSAGE_BEGIN(MSG_ONE_UNRELIABLE, gmsgCsdInv, nullptr, pTo->pev);
			WRITE_BYTE(i);
			WRITE_LONG(pMate->pev->weapons);
			WRITE_BYTE(pMate->m_bHasDefuser ? 1 : 0);
			WRITE_COORD(pMate->pev->origin.x);
			WRITE_COORD(pMate->pev->origin.y);
			WRITE_COORD(pMate->pev->origin.z);
		MESSAGE_END();
	}
}

""" + hook + "\tCSD_SendTeamInv(this);\n\n", "CSD_SendTeamInv")

edit(D + "client.cpp", "void LinkUserMessages()\n", "extern int gmsgCsdInv;\n\nvoid LinkUserMessages()\n", "extern int gmsgCsdInv")
a = 'gmsgHealthInfo    = REG_USER_MSG("HealthInfo", 5);\n#endif\n'
edit(D + "client.cpp", a, a + '\tgmsgCsdInv        = REG_USER_MSG("CsdInv", -1);\n', 'REG_USER_MSG("CsdInv"')

# client
edit(C + "hud.cpp", "\tm_Radar.Init();\n", """\tm_Radar.Init();
\tgEngfuncs.pfnRegisterVariable( "hud_teamequipment", "1", FCVAR_ARCHIVE );
\t{
\t\textern int CSD_MsgInv( const char *pszName, int iSize, void *pbuf );
\t\tgEngfuncs.pfnHookUserMsg( "CsdInv", CSD_MsgInv );
\t}
""", "hud_teamequipment")

R = C + "hud_redraw.cpp"
edit(R, '#include "draw_util.h"\n', '#include "draw_util.h"\n#include "com_model.h"\n#include "parsemsg.h"\n', '"com_model.h"')
edit(R, "int CHud :: Redraw( float flTime, int intermission )\n{\n", r"""static struct
{
	int weapons;
	bool kit;
	float time;
	vec3_t origin;
} csd_inv[33];

int CSD_MsgInv( const char *pszName, int iSize, void *pbuf )
{
	BufferReader reader( pszName, pbuf, iSize );
	const int i = reader.ReadByte();

	if( i < 1 || i > 32 )
		return 1;

	csd_inv[i].weapons = reader.ReadLong();
	csd_inv[i].kit = reader.ReadByte() != 0;
	for( int k = 0; k < 3; k++ )
		csd_inv[i].origin[k] = reader.ReadCoord();
	csd_inv[i].time = gHUD.m_flTime;
	return 1;
}

static void CSD_Append( char *out, size_t size, const char *word )
{
	if( out[0] )
		strncat( out, " ", size - strlen( out ) - 1 );
	strncat( out, word, size - strlen( out ) - 1 );
}

static void CSD_TeamInfo( float flTime )
{
	// indexed by weapon id
	static const char *names[31] = { "", "P228", "", "SCOUT", "HE", "XM1014", "C4", "MAC10", "AUG", "SMOKE",
		"ELITE", "FIVESEVEN", "UMP45", "SG550", "GALIL", "FAMAS", "USP", "GLOCK", "AWP", "MP5", "M249", "M3",
		"M4A1", "TMP", "G3SG1", "FLASH", "DEAGLE", "SG552", "AK47", "", "P90" };
	static float spawnTime = -100.0f;
	static bool wasDead = true;

	cl_entity_t *me = gEngfuncs.GetLocalPlayer();
	const int mine = gHUD.m_Scoreboard.m_iPlayerNum;

	if( !me || mine < 1 || mine > 32 )
		return;

	const int team = g_PlayerExtraInfo[mine].teamnumber;
	const bool dead = g_PlayerExtraInfo[mine].dead != 0;

	if(( wasDead && !dead ) || flTime < spawnTime )
		spawnTime = flTime;
	wasDead = dead;

	const int mode = (int)gEngfuncs.pfnGetCvarFloat( "hud_teamequipment" );

	if( mode <= 0 || dead || ( team != TEAM_TERRORIST && team != TEAM_CT )
		|| ( mode == 1 && flTime - spawnTime > 20.0f ))
		return;

	for( int i = 1; i <= 32; i++ )
	{
		if( i == mine || g_PlayerExtraInfo[i].dead || g_PlayerExtraInfo[i].teamnumber != team )
			continue;

		cl_entity_t *ent = gEngfuncs.GetEntityByIndex( i );
		const bool seen = ent && ent->player && ent->curstate.messagenum == me->curstate.messagenum;
		const bool sent = csd_inv[i].time <= flTime && flTime - csd_inv[i].time < 1.5f;

		if( !seen && !sent )
			continue;

		vec3_t head, screen;
		for( int k = 0; k < 3; k++ )
			head[k] = seen ? ent->origin[k] : csd_inv[i].origin[k];
		head[2] += 45.0f;

		if( gEngfuncs.pTriAPI->WorldToScreen( head, screen ))
			continue;

		const int x = (int)(( 1.0f + screen[0] ) * ScreenWidth * 0.5f );
		const int y = (int)(( 1.0f - screen[1] ) * ScreenHeight * 0.5f );

		if( x < 0 || x >= ScreenWidth || y < 0 || y >= ScreenHeight )
			continue;

		hud_player_info_t info;
		gEngfuncs.pfnGetPlayerInfo( i, &info );

		char guns[128] = "", nades[64] = "";

		if( sent )
		{
			for( int id = 1; id <= 30; id++ )
			{
				if( !( csd_inv[i].weapons & ( 1 << id )) || !names[id][0] )
					continue;

				if( id == 4 || id == 6 || id == 9 || id == 25 ) // grenades and the bomb
					CSD_Append( nades, sizeof( nades ), names[id] );
				else
					CSD_Append( guns, sizeof( guns ), names[id] );
			}
			if( csd_inv[i].kit )
				CSD_Append( nades, sizeof( nades ), "KIT" );
		}
		else
		{
			// joined someone else's server: only the weapon in hand is known
			model_t *model = gEngfuncs.hudGetModelByIndex( ent->curstate.weaponmodel );
			const char *p = model ? strstr( model->name, "p_" ) : NULL;

			if( p )
			{
				int n = 0;

				for( p += 2; *p && *p != '.' && n < 31; p++ )
					guns[n++] = toupper((unsigned char)*p );
				guns[n] = 0;
			}
			if( g_PlayerExtraInfo[i].has_c4 )
				CSD_Append( nades, sizeof( nades ), "C4" );
			if( g_PlayerExtraInfo[i].has_defuse_kit )
				CSD_Append( nades, sizeof( nades ), "KIT" );
		}

		const int r = team == TEAM_CT ? 120 : 255;
		const int g = team == TEAM_CT ? 200 : 180;
		const int b = team == TEAM_CT ? 255 : 80;

		if( info.name )
			DrawUtils::DrawHudString( x - DrawUtils::HudStringLen( info.name ) / 2, y - 48, ScreenWidth, info.name, r, g, b );
		DrawUtils::DrawHudString( x - DrawUtils::HudStringLen( guns ) / 2, y - 32, ScreenWidth, guns, 255, 255, 255 );
		DrawUtils::DrawHudString( x - DrawUtils::HudStringLen( nades ) / 2, y - 16, ScreenWidth, nades, 255, 220, 120 );
	}
}

int CHud :: Redraw( float flTime, int intermission )
{
""", "CSD_TeamInfo")

edit(R, "\t\t// CS-Droid: gc speedometer (-1 = default position)\n",
     "\t\tif( !intermission )\n\t\t\tCSD_TeamInfo( flTime );\n\n\t\t// CS-Droid: gc speedometer (-1 = default position)\n",
     "CSD_TeamInfo( flTime );")
print("ok teaminfo")
PY
