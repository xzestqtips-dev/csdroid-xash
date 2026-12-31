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
cat > xash3d-fwgs/android/app/src/main/java/su/xash/engine/CsdTouchView.java <<'JAVA'
package su.xash.engine;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.os.Build;
import android.util.SparseArray;
import android.view.MotionEvent;
import android.view.View;

import java.util.ArrayList;
import java.util.Collections;
import java.util.concurrent.ConcurrentLinkedQueue;

/** diii4a-style full-screen layer. Buttons mirror the engine's own touch layout (touch.cfg). */
public class CsdTouchView extends View {
	private static final class Btn {
		String name = "", cmd = "";
		float x1, y1, x2, y2;
		float cx, cy, w, h; // as shown: fractions of the full screen
	}

	private static final class Finger {
		Btn btn;
		float x, y, ox, oy;
		boolean look, stick;
	}

	private ArrayList<Btn> buttons = new ArrayList<>();
	private final SparseArray<Finger> fingers = new SparseArray<>();
	private final ConcurrentLinkedQueue<String> events = new ConcurrentLinkedQueue<>();
	private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
	private final SharedPreferences prefs;
	private float forwardZone = .12f, sideZone = .07f;
	private float side, forward, lookX, lookY;
	private int alpha;
	private boolean editing;
	private Btn selected;

	public CsdTouchView(Context c) {
		super(c);
		prefs = c.getSharedPreferences("csdtouch2", Context.MODE_PRIVATE);
		alpha = prefs.getInt("alpha", 110);
	}

	/** UI thread: "zones" line, then name, command, x1, y1, x2, y2 per visible button */
	public void setLayout(String text) {
		ArrayList<Btn> list = new ArrayList<>();
		String[] lines = text.split("\n");
		try {
			String[] z = lines[0].split("\t");
			forwardZone = Math.max(.01f, Float.parseFloat(z[0]));
			sideZone = Math.max(.01f, Float.parseFloat(z[1]));
			for (int i = 1; i < lines.length; i++) {
				String[] t = lines[i].split("\t", -1);
				if (t.length != 6) continue;
				Btn b = new Btn();
				b.name = t[0];
				b.cmd = t[1];
				b.x1 = Float.parseFloat(t[2]);
				b.y1 = Float.parseFloat(t[3]);
				b.x2 = Float.parseFloat(t[4]);
				b.y2 = Float.parseFloat(t[5]);
				place(b);
				list.add(b);
			}
		} catch (NumberFormatException e) {
			return;
		}
		buttons = list;
		selected = null;
		invalidate();
	}

	/** the old position and size, unless it was changed in this editor */
	private void place(Btn b) {
		b.cx = prefs.getFloat(b.name + ".x", (b.x1 + b.x2) / 2);
		b.cy = prefs.getFloat(b.name + ".y", (b.y1 + b.y2) / 2);
		float k = prefs.getFloat(b.name + ".s", 1);
		b.w = (b.x2 - b.x1) * k;
		b.h = (b.y2 - b.y1) * k;
	}

	/** engine thread: presses ("1 name") and releases ("0 name"), or null */
	public String takeCommands() {
		StringBuilder s = null;
		for (String c; (c = events.poll()) != null; ) {
			if (s == null) s = new StringBuilder();
			s.append(c).append('\n');
		}
		return s == null ? null : s.toString();
	}

	/** engine thread: forward, side, look x, look y */
	public synchronized float[] takeMove() {
		float[] m = { forward, side, lookX, lookY };
		lookX = lookY = 0;
		return m;
	}

	public void releaseAll() {
		for (int i = 0; i < fingers.size(); i++) up(fingers.valueAt(i));
		fingers.clear();
		synchronized (this) { side = forward = lookX = lookY = 0; }
		editing = false;
		invalidate();
	}

	private static boolean isZone(Btn b) {
		return b.cmd.equals("_move");
	}

	private static boolean isStick(Btn b) {
		return b.cmd.equals("_move") || b.cmd.equals("_joy") || b.cmd.equals("_dpad");
	}

	private boolean inside(Btn b, float x, float y) {
		return Math.abs(x - b.cx * getWidth()) <= b.w * getWidth() / 2
				&& Math.abs(y - b.cy * getHeight()) <= b.h * getHeight() / 2;
	}

	private Btn find(float x, float y) {
		Btn zone = null;
		for (int i = buttons.size() - 1; i >= 0; i--) {
			Btn b = buttons.get(i);
			if (b.cmd.equals("_look") || !inside(b, x, y)) continue;
			if (!isZone(b)) return b;
			zone = b;
		}
		return editing ? null : zone;
	}

	private float editX() { return getWidth() * .5f; }
	private float editY() { return getHeight() * .06f; }

	private void up(Finger f) {
		if (f.stick) synchronized (this) { side = forward = 0; }
		else if (f.btn != null && !editing) events.add("0 " + f.btn.name);
	}

	private void down(int id, float x, float y) {
		float unit = getHeight() * .06f;
		if (Math.abs(x - editX()) < unit && Math.abs(y - editY()) < unit) {
			boolean on = !editing;
			releaseAll();
			editing = on;
			selected = null;
			return;
		}
		Finger f = new Finger();
		f.x = x; f.y = y;
		Btn b = find(x, y);
		if (editing) {
			if (b != null) selected = b;
			else if (Math.abs(y - getHeight() * .25f) < getHeight() * .07f) tool(x / getWidth());
			f.btn = b;
		} else if (b != null && isStick(b)) {
			f.stick = true;
			f.btn = b;
			// a move zone starts where the finger lands, a joystick at its centre
			f.ox = isZone(b) ? x : b.cx * getWidth();
			f.oy = isZone(b) ? y : b.cy * getHeight();
			fingers.put(id, f);
			move(f, x, y);
			return;
		} else if (b != null) {
			f.btn = b;
			f.look = b.cmd.startsWith("+attack");
			events.add("1 " + b.name);
		} else {
			f.look = true;
		}
		fingers.put(id, f);
	}

	private void tool(float x) {
		if (x >= .2f && x < .35f) resize(.9f);
		else if (x >= .35f && x < .5f) resize(1.1f);
		else if (x >= .5f && x < .65f) {
			alpha = alpha >= 230 ? 50 : alpha + 30;
			prefs.edit().putInt("alpha", alpha).apply();
		} else if (x >= .65f && x < .8f) { // back to the old layout
			prefs.edit().clear().apply();
			alpha = 110;
			for (Btn b : buttons) place(b);
		}
	}

	private void resize(float by) {
		if (selected == null) return;
		float k = prefs.getFloat(selected.name + ".s", 1) * by;
		prefs.edit().putFloat(selected.name + ".s", Math.max(.4f, Math.min(3, k))).apply();
		place(selected);
	}

	private void move(Finger f, float x, float y) {
		if (editing) {
			if (f.btn != null && !isZone(f.btn) && (x != f.x || y != f.y)) {
				f.btn.cx = Math.max(0, Math.min(1, x / getWidth()));
				f.btn.cy = Math.max(0, Math.min(1, y / getHeight()));
				prefs.edit().putFloat(f.btn.name + ".x", f.btn.cx).putFloat(f.btn.name + ".y", f.btn.cy).apply();
			}
		} else if (f.stick) {
			float rx = isZone(f.btn) ? sideZone * getWidth() : f.btn.w * getWidth() / 2;
			float ry = isZone(f.btn) ? forwardZone * getHeight() : f.btn.h * getHeight() / 2;
			synchronized (this) {
				side = Math.max(-1, Math.min(1, (x - f.ox) / rx));
				forward = Math.max(-1, Math.min(1, (f.oy - y) / ry));
			}
		} else if (f.look) {
			synchronized (this) {
				lookX += (x - f.x) / getWidth();
				lookY += (y - f.y) / getHeight();
			}
		}
		f.x = x; f.y = y;
	}

	@Override
	public boolean onTouchEvent(MotionEvent e) {
		int a = e.getActionMasked(), i = e.getActionIndex();
		if (a == MotionEvent.ACTION_DOWN || a == MotionEvent.ACTION_POINTER_DOWN) {
			down(e.getPointerId(i), e.getX(i), e.getY(i));
		} else if (a == MotionEvent.ACTION_MOVE) {
			for (int p = 0; p < e.getPointerCount(); p++) {
				Finger f = fingers.get(e.getPointerId(p));
				if (f != null) move(f, e.getX(p), e.getY(p));
			}
		} else if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_POINTER_UP) {
			Finger f = fingers.get(e.getPointerId(i));
			if (f != null) {
				up(f);
				fingers.remove(e.getPointerId(i));
			}
		} else if (a == MotionEvent.ACTION_CANCEL) {
			boolean was = editing;
			releaseAll();
			editing = was;
		}
		invalidate();
		return true;
	}

	private void oval(Canvas c, float x, float y, float rx, float ry, String label, boolean on) {
		paint.setStyle(Paint.Style.FILL);
		paint.setColor(on ? 0xffffb000 : 0xff000000);
		paint.setAlpha(alpha / 2);
		c.drawOval(x - rx, y - ry, x + rx, y + ry, paint);
		paint.setStyle(Paint.Style.STROKE);
		paint.setStrokeWidth(Math.max(2, getHeight() * .004f));
		paint.setColor(0xffffffff);
		paint.setAlpha(alpha);
		c.drawOval(x - rx, y - ry, x + rx, y + ry, paint);
		paint.setStyle(Paint.Style.FILL);
		paint.setTextAlign(Paint.Align.CENTER);
		paint.setTextSize(Math.min(ry * .5f, getHeight() * .03f));
		c.drawText(label, x, y + paint.getTextSize() * .35f, paint);
	}

	@Override
	protected void onDraw(Canvas c) {
		float w = getWidth(), h = getHeight();
		for (Btn b : buttons) {
			if (isZone(b) || b.cmd.equals("_look")) continue;
			String label = b.name.matches("w[0-9]") ? b.name.substring(1) : b.name.replace('_', ' ').toUpperCase();
			oval(c, b.cx * w, b.cy * h, b.w * w / 2, b.h * h / 2, label, editing && b == selected);
		}
		oval(c, editX(), editY(), h * .05f, h * .05f, editing ? "DONE" : "EDIT", editing);
		if (editing) {
			String[] tools = { "SMALLER", "BIGGER", "OPACITY", "RESET" };
			for (int i = 0; i < tools.length; i++)
				oval(c, w * (.275f + .15f * i), h * .25f, h * .07f, h * .07f, tools[i], false);
		}
	}

	@Override
	protected void onLayout(boolean changed, int l, int t, int r, int b) {
		super.onLayout(changed, l, t, r, b);
		// keep the Android back gesture off the side buttons
		if (Build.VERSION.SDK_INT >= 29)
			setSystemGestureExclusionRects(Collections.singletonList(new Rect(0, 0, r - l, b - t)));
	}
}
JAVA
# Replaces the in-game touch controls with a full-screen Android layer (CsdTouchView).
# Menus, buy/team/radio menus stay on the engine. csd_overlay 0 = old controls.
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
    sub("static CVAR_DEFINE( touch_emulate", "static CVAR_DEFINE_AUTO( csd_overlay, \"1\", FCVAR_ARCHIVE, \"full-screen Android touch controls\" );\nstatic void Touch_CsdLook( float dx, float dy );\nstatic qboolean Touch_CsdActive( void );\nstatic CVAR_DEFINE( touch_emulate")
    sub("Cvar_RegisterVariable( &touch_sensitivity );", "Cvar_RegisterVariable( &touch_sensitivity );\n\tCvar_RegisterVariable( &csd_overlay );")
    sub("void Touch_GetMove( float *forward, float *side, float *pitch, float *yaw )\n{\n",
        '''static void Touch_CsdLook( float dx, float dy )
{
''' + block + '''}

static qboolean Touch_CsdActive( void )
{
#if XASH_ANDROID
	return csd_overlay.value && cls.key_dest == key_game && cls.state == ca_active && !touch.clientonly;
#else
	return false;
#endif
}

// presses and releases from the Android layer, run the same way as engine touches
void Touch_CsdInput( const char *events )
{
	while( *events )
	{
		const char *end = Q_strchr( events, '\\n' );
		char name[32];
		int down = events[0] == '1';

		if( !end || end - events < 3 )
			break;

		Q_strncpy( name, events + 2, Q_min( sizeof( name ), (size_t)( end - events - 1 )));
		events = end + 1;

		for( touch_button_t *b = touch.list_user.first; b; b = b->next )
		{
			char command[256];

			if( b->type != touch_command || Q_strcmp( b->name, name ))
				continue;

			if( b->command[0] == '+' && FBitSet( b->flags, TOUCH_FL_COMMAND_LATCH ))
			{
				if( !down )
					break;
				b->latched = !b->latched;
				Q_snprintf( command, sizeof( command ), "%c%s\\n", b->latched ? '+' : '-', b->command + 1 );
			}
			else if( down )
				Q_snprintf( command, sizeof( command ), "%s\\n", b->command );
			else if( b->command[0] == '+' )
				Q_snprintf( command, sizeof( command ), "-%s\\n", b->command + 1 );
			else break;

			Touch_AddButtonCommand( b, command );
			break;
		}
	}
}

void Touch_CsdFrame( void )
{
#if XASH_ANDROID
	static char layout[16384], last[16384];
	qboolean active = Touch_CsdActive( ), changed = false;

	if( active )
	{
		size_t len = Q_snprintf( layout, sizeof( layout ), "%f\\t%f\\n", touch_forwardzone.value, touch_sidezone.value );

		for( touch_button_t *b = touch.list_user.first; b && len < sizeof( layout ) - 400; b = b->next )
		{
			if( !Touch_IsVisible( b ) || b->type == touch_wheel || !Q_strcmp( b->command, "touch_enableedit" ))
				continue;

			len += Q_snprintf( layout + len, sizeof( layout ) - len, "%s\\t%s\\t%f\\t%f\\t%f\\t%f\\n",
				b->name, b->type == touch_command ? b->command : ( b->type == touch_move ? "_move" :
				( b->type == touch_look ? "_look" : "_joy" )), b->x1, b->y1, b->x2, b->y2 );
		}

		for( char *p = layout; *p; p++ )
			if( (byte)*p > 127 ) *p = '?';

		if( Q_strcmp( layout, last ))
		{
			Q_strncpy( last, layout, sizeof( last ));
			changed = true;
		}
	}
	else last[0] = 0;

	Android_CsdFrame( active, changed ? layout : NULL );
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
    sub("void Touch_Draw( qboolean in_menu )\n{\n", "void Touch_Draw( qboolean in_menu )\n{\n\tif( Touch_CsdActive( ))\n\t\treturn;\n\n")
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
\t\tif (layout != null)\n\t\t\trunOnUiThread(() -> { if (csdTouch != null) csdTouch.setLayout(layout); });\n\t\treturn csdTouch == null ? null : csdTouch.takeCommands();
\t}

\tprivate float[] csdMove() {
\t\treturn csdTouch == null ? null : csdTouch.takeMove();
\t}

\tprivate static int csdReqW, csdReqH;
''', "CsdTouchView csdTouch")
edit(J, "\t\tSoftKeyboardPan.assistActivity(this);\n",
     "\t\tSoftKeyboardPan.assistActivity(this);\n\n\t\tcsdTouch = new CsdTouchView(this);\n\t\tcsdTouch.setVisibility(View.GONE);\n\t\taddContentView(csdTouch, new android.view.ViewGroup.LayoutParams(-1, -1));\n",
     "new CsdTouchView")
print("ok touch")
PY
