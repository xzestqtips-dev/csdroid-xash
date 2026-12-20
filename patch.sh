#!/usr/bin/env bash
# Run from the directory that holds xash3d-fwgs/ and cs16-client/
set -euo pipefail
E=xash3d-fwgs/android
C=cs16-client
A=$E/app/src/main

# 1. client/server/menu libs as a library module
mkdir -p $E/cs16lib
cp overlay/cs16lib/build.gradle.kts $E/cs16lib/
grep -q cs16lib $E/settings.gradle.kts || echo 'include(":cs16lib")' >> $E/settings.gradle.kts
grep -q 'project(":cs16lib")' $E/app/build.gradle.kts || \
  sed -i 's|^dependencies {|dependencies {\n\timplementation(project(":cs16lib"))|' $E/app/build.gradle.kts

# 2. loader activity + empty game-data folders
cp overlay/java/AssetLoaderActivity.java $A/java/su/xash/engine/
mkdir -p $A/assets/valve $A/assets/cstrike
touch $A/assets/valve/.keep $A/assets/cstrike/.keep

# 3. cs16 extras (touch UI, gfx, sounds) into assets, same as upstream CMake does
# upstream also registers 3rdparty/extras/xash-extras as an asset dir, which
# collides with these files ("Duplicate resources"). Merge both into app assets.
sed -i '/3rdparty\/extras\/xash-extras/d' $E/app/build.gradle.kts
cp -r xash3d-fwgs/3rdparty/extras/xash-extras/. $A/assets/
rm -rf $A/assets/.git
cp -r $C/3rdparty/cs16client-extras/* $A/assets/

# 4. loader becomes the launcher; original MainActivity loses its LAUNCHER filter
python3 - <<PY
import re
p="$A/AndroidManifest.xml"
s=open(p).read()
if 'AssetLoaderActivity' not in s:
    s=re.sub(r'(<activity\s+android:name="\.MainActivity"[^>]*>)\s*<intent-filter>.*?</intent-filter>', r'\1', s, count=1, flags=re.S)
    act='''<activity android:name=".AssetLoaderActivity" android:exported="true"
\t\tandroid:theme="@android:style/Theme.NoTitleBar.Fullscreen"
\t\tandroid:screenOrientation="sensorLandscape">
\t\t<intent-filter><action android:name="android.intent.action.MAIN"/>
\t\t<category android:name="android.intent.category.LAUNCHER"/></intent-filter></activity>
\t\t'''
    s=s.replace('<provider',act+'<provider',1)
    open(p,'w').write(s)
PY
grep -c LAUNCHER $A/AndroidManifest.xml

# 5. custom resolution: apply the size chosen in the loader to the SDL surface
python3 - <<PY
p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
if "fixedw" not in s:
    a="super.onCreate(savedInstanceState);"
    b=a+"""
\t\tint fw = getIntent().getIntExtra("fixedw", 0), fh = getIntent().getIntExtra("fixedh", 0);
\t\tif (fw > 0 && fh > 0 && mSurface != null) mSurface.getHolder().setFixedSize(fw, fh);
"""
    assert a in s
    open(p,"w").write(s.replace(a,b,1))
PY
grep -c fixedw $E/app/src/main/java/su/xash/engine/XashActivity.java

# 6. fullscreen: aspect ratio, resizeable, cutout
python3 - <<PY
p="$A/AndroidManifest.xml"
s=open(p).read()
if 'android.max_aspect' not in s:
    if 'resizeableActivity' not in s:
        s=s.replace('<application','<application android:resizeableActivity="true"',1)
    s=s.replace('</application>','<meta-data android:name="android.max_aspect" android:value="3.0"/></application>',1)
    open(p,'w').write(s)

p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
if "layoutInDisplayCutoutMode" not in s:
    a="super.onCreate(savedInstanceState);"
    b=a+"""
\t\tif (android.os.Build.VERSION.SDK_INT >= 28) {
\t\t\tandroid.view.WindowManager.LayoutParams lp = getWindow().getAttributes();
\t\t\tlp.layoutInDisplayCutoutMode = android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
\t\t\tgetWindow().setAttributes(lp);
\t\t}
"""
    assert a in s
    open(p,"w").write(s.replace(a,b,1))
PY
grep -c max_aspect $A/AndroidManifest.xml
grep -c layoutInDisplayCutoutMode $E/app/src/main/java/su/xash/engine/XashActivity.java

# 7. stretch the game surface to fill the whole screen.
# A SurfaceView with a fixed buffer size and WRAP_CONTENT is measured at the
# buffer size (so 960x720 sits in the top-left corner). It must be MATCH_PARENT;
# re-apply it after layout in case SDL resets the params.
python3 - <<PY
p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
old="if (fw > 0 && fh > 0 && mSurface != null) mSurface.getHolder().setFixedSize(fw, fh);"
new="""if (fw > 0 && fh > 0 && mSurface != null) {
\t\t\tmSurface.getHolder().setFixedSize(fw, fh);
\t\t\tcsdStretch();
\t\t\tmSurface.post(() -> csdStretch());
\t\t\tmSurface.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
\t\t\t\tandroid.view.ViewParent pp = v.getParent();
\t\t\t\tif (pp instanceof android.view.View && (r - l) < ((android.view.View) pp).getWidth()) csdStretch();
\t\t\t});
\t\t}"""
assert old in s
s=s.replace(old,new,1)
m="""\t// CS-Droid: make the game surface fill its parent so the fixed-size buffer is scaled to the screen
\tprivate void csdStretch() {
\t\tif (mSurface == null) return;
\t\tandroid.view.ViewGroup.LayoutParams p = mSurface.getLayoutParams();
\t\tif (p == null) return;
\t\tif (p.width != android.view.ViewGroup.LayoutParams.MATCH_PARENT || p.height != android.view.ViewGroup.LayoutParams.MATCH_PARENT) {
\t\t\tp.width = android.view.ViewGroup.LayoutParams.MATCH_PARENT;
\t\t\tp.height = android.view.ViewGroup.LayoutParams.MATCH_PARENT;
\t\t\tmSurface.setLayoutParams(p);
\t\t}
\t}

"""
k="\t// JNI reads a snapshot"
assert k in s
s=s.replace(k,m+k,1)
open(p,"w").write(s)
PY
grep -c csdStretch $E/app/src/main/java/su/xash/engine/XashActivity.java

# 8. own identity: new package id + app name + CS 1.6 icon, so it installs
# next to (and never conflicts with) the official Xash3D FWGS app.
# namespace stays su.xash.engine so the Java/Kotlin classes are untouched.
APP_ID="com.counterstrike.android"
APP_NAME="Counter Strike Android"
sed -i "s|applicationId = \"su.xash.engine\"|applicationId = \"$APP_ID\"|" $E/app/build.gradle.kts
sed -i "s|<string name=\"app_name\" translatable=\"false\">[^<]*</string>|<string name=\"app_name\" translatable=\"false\">$APP_NAME</string>|" $A/res/values/strings.xml
rm -rf $A/res/mipmap-anydpi-v26 $A/res/mipmap-*/ic_launcher_foreground.png $A/res/mipmap-*/ic_launcher_round.png
sed -i 's| android:roundIcon="[^"]*"||' $A/AndroidManifest.xml
cp -r overlay/res/. $A/res/
grep -c "$APP_ID" $E/app/build.gradle.kts
grep -c "$APP_NAME" $A/res/values/strings.xml

# 9. smaller APK (code/libs only, game data and assets untouched):
#    - no x86 build (the cs16 client libs are ARM-only anyway)
#    - strip debug symbols from the .so files (upstream keeps them all)
sed -i 's|setOf("armeabi-v7a", "arm64-v8a", "x86")|setOf("armeabi-v7a", "arm64-v8a")|' $E/app/build.gradle.kts
sed -i '/keepDebugSymbols.add/d' $E/app/build.gradle.kts
grep -c '"x86"' $E/app/build.gradle.kts || true
grep -c keepDebugSymbols $E/app/build.gradle.kts || true

# 10. drop translations (English only) and stray .git folders
for d in $A/res/values-*; do
  case "$(basename $d)" in
    values-[a-z][a-z]|values-[a-z][a-z][a-z]|values-[a-z][a-z]-r[A-Z][A-Z]) rm -rf "$d" ;;
  esac
done
find $A/assets -name .git -prune -exec rm -rf {} +
ls -d $A/res/values* | tr '\n' ' '; echo

# 11. save settings (config.cfg) whenever the app goes to the background.
# The engine only writes config.cfg on a clean quit, and Android usually kills
# the app instead, so settings/key binds/sensitivity were lost.
python3 - <<PY
p="xash3d-fwgs/engine/platform/sdl2/host_sdl2.c"
s=open(p).read()
old="""\t\tcase SDL_WINDOWEVENT_FOCUS_LOST:
\t\t\tSDLash_ActiveEvent( false );
\t\t\tbreak;"""
new="""\t\tcase SDL_WINDOWEVENT_FOCUS_LOST:
\t\t\tSDLash_ActiveEvent( false );
#if XASH_ANDROID
\t\t\tif( host.type == HOST_NORMAL && host.status != HOST_SHUTDOWN )
\t\t\t\tHost_WriteConfig();
#endif
\t\t\tbreak;"""
assert old in s
open(p,"w").write(s.replace(old,new,1))
PY
grep -c "Host_WriteConfig" xash3d-fwgs/engine/platform/sdl2/host_sdl2.c

# 12. touch accuracy with a stretched surface.
# The surface is a fixed-size buffer (e.g. 800x600) stretched over the screen, and
# SDL normalises touches by that BUFFER size, so taps land in the wrong place.
# We feed SDL's native touch entry point coordinates normalised by the VIEW size
# instead: a finger at 50% of the screen is always 0.5, whatever buffer size the
# game renders at. Mouse/DeX/pen events still go through SDL as before.
# IMPORTANT: SDLSurface.handleResume() calls setOnTouchListener(this) on every
# resume/focus change, which silently REPLACED an externally set listener and
# brought SDL's buffer-size maths back. So we subclass the surface and override
# onTouch (createSDLSurface hook) rather than installing a listener.
python3 - <<PY
p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
if "csdTouchSurface" not in s:
    m="""\t// CS-Droid: csdTouchSurface - normalise touches by the on-screen view size, independent of SDL's buffer-size bookkeeping
\t@Override
\tprotected org.libsdl.app.SDLSurface createSDLSurface(android.content.Context ctx) {
\t\treturn new org.libsdl.app.SDLSurface(ctx) {
\t\t\t@Override
\t\t\tpublic boolean onTouch(android.view.View v, android.view.MotionEvent e) {
\t\t\t\tint src = e.getSource();
\t\t\t\tfloat vw = v.getWidth(), vh = v.getHeight();
\t\t\t\tif (vw <= 0 || vh <= 0 || (src & android.view.InputDevice.SOURCE_MOUSE) == android.view.InputDevice.SOURCE_MOUSE
\t\t\t\t\t|| (src & android.view.InputDevice.SOURCE_TOUCHSCREEN) != android.view.InputDevice.SOURCE_TOUCHSCREEN)
\t\t\t\t\treturn super.onTouch(v, e);
\t\t\t\tint dev = e.getDeviceId();
\t\t\t\tif (dev < 0) dev -= 1;
\t\t\t\tint action = e.getActionMasked();
\t\t\t\tif (action == android.view.MotionEvent.ACTION_MOVE || action == android.view.MotionEvent.ACTION_CANCEL) {
\t\t\t\t\tint a = action == android.view.MotionEvent.ACTION_CANCEL ? android.view.MotionEvent.ACTION_UP : action;
\t\t\t\t\tfor (int i = 0; i < e.getPointerCount(); i++)
\t\t\t\t\t\tcsdSendTouch(dev, e.getPointerId(i), a, e.getX(i) / vw, e.getY(i) / vh, e.getPressure(i));
\t\t\t\t} else if (action == android.view.MotionEvent.ACTION_DOWN || action == android.view.MotionEvent.ACTION_UP) {
\t\t\t\t\tcsdSendTouch(dev, e.getPointerId(0), action, e.getX(0) / vw, e.getY(0) / vh, e.getPressure(0));
\t\t\t\t} else if (action == android.view.MotionEvent.ACTION_POINTER_DOWN || action == android.view.MotionEvent.ACTION_POINTER_UP) {
\t\t\t\t\tint i = e.getActionIndex();
\t\t\t\t\tcsdSendTouch(dev, e.getPointerId(i), action, e.getX(i) / vw, e.getY(i) / vh, e.getPressure(i));
\t\t\t\t}
\t\t\t\treturn true;
\t\t\t}
\t\t};
\t}

\tprivate static void csdSendTouch(int dev, int finger, int action, float x, float y, float p) {
\t\tSDLActivity.onNativeTouch(dev, finger, action, Math.max(0f, Math.min(1f, x)), Math.max(0f, Math.min(1f, y)), Math.min(p, 1.0f));
\t}

"""
    k="\t// JNI reads a snapshot"
    assert k in s
    s=s.replace(k,m+k,1)
    open(p,"w").write(s)
PY
grep -c csdTouchSurface $E/app/src/main/java/su/xash/engine/XashActivity.java

# 13. native-sized touch buttons when a custom resolution is chosen.
# With a fixed (e.g. 4:3) buffer stretched to the screen, button *fractions* already
# match native, but round/square buttons get stretched wide and a saved native
# aspect ratio squashes the layout. When fixedw/fixedh is set, Java passes the
# device's native aspect as touch_native_aspect; the engine then (a) lays the
# profile out in the buffer's own aspect and (b) builds square buttons so they are
# square on the real screen. Not set => engine behaviour is unchanged.
python3 - <<PY
p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
if "touch_native_aspect" not in s:
    a='if (argv == null) argv = "-console -log";'
    assert a in s
    b=a+"""
\t\tint cfw = getIntent().getIntExtra("fixedw", 0), cfh = getIntent().getIntExtra("fixedh", 0);
\t\tif (cfw > 0 && cfh > 0) {
\t\t\tandroid.util.DisplayMetrics dm = new android.util.DisplayMetrics();
\t\t\tgetWindowManager().getDefaultDisplay().getRealMetrics(dm);
\t\t\tfloat na = Math.min(dm.widthPixels, dm.heightPixels) / (float) Math.max(dm.widthPixels, dm.heightPixels);
\t\t\targv += " +set touch_native_aspect " + na;
\t\t}"""
    open(p,"w").write(s.replace(a,b,1))

p="xash3d-fwgs/engine/client/input/in_touch.c"
s=open(p).read()
if "touch_native_aspect" not in s:
    a='static CVAR_DEFINE( touch_emulate'
    assert a in s
    s=s.replace(a,'static CVAR_DEFINE_AUTO( touch_native_aspect, "0", FCVAR_FILTERABLE, "native screen aspect (h/w) when a custom resolution is used, 0 = off" );\n'+a,1)
    a="static inline float Touch_ProfileAspectRatio( void )\n{\n"
    assert a in s
    s=s.replace(a,a+"\tif( touch_native_aspect.value >= 0.25f && refState.width > 0 && refState.height > 0 )\n\t\treturn (float)refState.height / refState.width;\n\n",1)
    a="static void Touch_ConfigAspectRatio_f( void )"
    assert a in s
    s=s.replace(a,"""// aspect used to shape round/square buttons: native screen aspect when a custom resolution is stretched
static inline float Touch_ShapeAspect( void )
{
\tfloat r = Touch_AspectRatio();
\tfloat prof = Touch_ProfileAspectRatio();
\tif( touch_native_aspect.value >= 0.25f && prof > 0.0f )
\t\tr *= touch_native_aspect.value / prof;
\treturn r;
}

"""+a,1)
    import re
    for old in ["( button->x2 - button->x1 ) / Touch_AspectRatio( ))",
                "( x2 - x1 ) / (Touch_AspectRatio()) * aspect",
                "(( x2 - x1 ) / Touch_AspectRatio()) * g_DefaultButtons"]:
        assert old in s, old
        s=s.replace(old,old.replace("Touch_AspectRatio","Touch_ShapeAspect"))
    a="\tCvar_RegisterVariable( &touch_safearea );"
    assert a in s
    s=s.replace(a,a+"\n\tCvar_RegisterVariable( &touch_native_aspect );",1)
    open(p,"w").write(s)
PY
grep -c touch_native_aspect $E/app/src/main/java/su/xash/engine/XashActivity.java xash3d-fwgs/engine/client/input/in_touch.c

# 14. keep touch.cfg in NATIVE terms even when saved under a custom resolution.
# Otherwise the render (e.g. 4:3) aspect would be written to touch_aspectratio and
# a later native launch would lay buttons out for the wrong aspect. Button x/y are
# fractions of the screen in both modes, so only the stored aspect needs fixing.
# Also skip the editor's aspect re-conversion while the override is active, since
# it would rescale y by (loaded native aspect / render aspect).
python3 - <<PY
p="xash3d-fwgs/engine/client/input/in_touch.c"
s=open(p).read()
if "Touch_SavedAspectRatio" not in s:
    a='FS_Printf( f, "touch_aspectratio %g\\\\n", Touch_ProfileAspectRatio());'
    assert a in s
    s=s.replace(a,'FS_Printf( f, "touch_aspectratio %g\\\\n", Touch_SavedAspectRatio());',1)
    a="// aspect used to shape round/square buttons"
    assert a in s
    s=s.replace(a,"""// aspect ratio written to touch.cfg: always the native one when a custom resolution is active
static inline float Touch_SavedAspectRatio( void )
{
\tif( touch_native_aspect.value >= 0.25f )
\t\treturn touch_native_aspect.value;
\treturn Touch_ProfileAspectRatio();
}

"""+a,1)
    a="\tif( touch.config_aspect_ratio != touch.actual_aspect_ratio )"
    assert a in s
    s=s.replace(a,"\tif( touch_native_aspect.value < 0.25f && touch.config_aspect_ratio != touch.actual_aspect_ratio )",1)
    open(p,"w").write(s)
PY
grep -c Touch_SavedAspectRatio xash3d-fwgs/engine/client/input/in_touch.c

# 15. resolution lives in the game: Options > Video > Video Modes.
# - engine command `csd_setres <w> <h>` (0 0 = native): saves settings, then asks
#   XashActivity to store the size and restart the whole app (new process, so the
#   engine re-initialises cleanly at the new surface size)
# - mainui Video Modes page gets Width/Height fields, a Native button and a
#   "restart now?" prompt; picking a list entry fills the fields
# - the loader runs in its own process (":loader") so it survives the game exiting
E="$E" C="$C" python3 - <<'PY'
import os
E=os.environ["E"]; C=os.environ["C"]
A=E+"/app/src/main"

# --- engine: JNI hook -------------------------------------------------------
p="xash3d-fwgs/engine/platform/android/android.c"
s=open(p).read()
if "csdApplyRes" not in s:
    a="\tjmethodID getWindowInsets;\n} jni;"
    assert a in s
    s=s.replace(a,"\tjmethodID getWindowInsets;\n\tjmethodID csdApplyRes;\n} jni;",1)
    a='jni.getWindowInsets = (*jni.env)->GetMethodID( jni.env, jni.actcls, "getWindowInsets", "()[F" );'
    assert a in s
    s=s.replace(a,a+'\n\tjni.csdApplyRes = (*jni.env)->GetMethodID( jni.env, jni.actcls, "csdApplyResolution", "(II)V" );',1)
    s+=r'''
/*
========================
Android_ApplyResolution

CS-Droid: store the render size and restart the app (0 0 = native)
========================
*/
void Android_ApplyResolution( int w, int h )
{
	if( !jni.env || !jni.csdApplyRes )
		return;

	(*jni.env)->CallVoidMethod( jni.env, jni.activity, jni.csdApplyRes, w, h );
}
'''
    open(p,"w").write(s)

p="xash3d-fwgs/engine/platform/platform.h"
s=open(p).read()
if "Android_ApplyResolution" not in s:
    a="void Android_GetWindowInsets( float insets[4] );"
    assert a in s
    open(p,"w").write(s.replace(a,a+"\nvoid Android_ApplyResolution( int w, int h );",1))

# --- engine: console command --------------------------------------------------
p="xash3d-fwgs/engine/client/vid_common.c"
s=open(p).read()
if "csd_setres" not in s:
    a="void VID_Init( void )"
    assert a in s
    s=s.replace(a,r'''#if XASH_ANDROID
static void CSD_SetRes_f( void )
{
	int w, h;

	if( Cmd_Argc() != 3 )
	{
		Con_Printf( S_USAGE "csd_setres <width> <height>  (0 0 = native)\n" );
		return;
	}

	w = Q_atoi( Cmd_Argv( 1 ));
	h = Q_atoi( Cmd_Argv( 2 ));

	if( w > 0 || h > 0 )
	{
		w = bound( 160, w, 8192 );
		h = bound( 120, h, 8192 );
	}
	else w = h = 0;

	Host_WriteConfig(); // keep settings across the restart
	Android_ApplyResolution( w, h );
}
#endif

'''+a,1)
    a='\tCmd_AddRestrictedCommand( "vid_setmode", VID_Mode_f, "display video mode" );'
    assert a in s
    s=s.replace(a,a+'\n#if XASH_ANDROID\n\tCmd_AddRestrictedCommand( "csd_setres", CSD_SetRes_f, "set render resolution and restart the app" );\n#endif',1)
    open(p,"w").write(s)

# --- java: store size + restart -----------------------------------------------
p=A+"/java/su/xash/engine/XashActivity.java"
s=open(p).read()
if "csdApplyResolution" not in s:
    m=r'''	// CS-Droid: called from the engine (csd_setres). Saves the size, starts the loader
	// in its own process, then ends this one so the engine restarts from scratch.
	private void csdApplyResolution(int w, int h) {
		try (java.io.FileOutputStream o = new java.io.FileOutputStream(new File(getFilesDir(), "csd_res.txt"))) {
			o.write((w + " " + h).getBytes());
		} catch (Exception e) { Log.e(TAG, "csd_res", e); }
		runOnUiThread(() -> {
			Intent i = new Intent(this, AssetLoaderActivity.class)
				.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK)
				.putExtra("relaunch", true);
			startActivity(i);
			new android.os.Handler(android.os.Looper.getMainLooper()).postDelayed(() -> {
				finishAndRemoveTask();
				System.exit(0);
			}, 350);
		});
	}

'''
    k="\t// JNI reads a snapshot"
    assert k in s
    open(p,"w").write(s.replace(k,m+k,1))

# R8 must not strip methods that are only called through JNI
p=A.replace("/src/main","")+"/proguard-rules.pro"
s=open(p).read()
if "csdApplyResolution" not in s:
    open(p,"a").write("\n-keepclassmembers class su.xash.engine.XashActivity { *; }\n")

# loader gets its own process
p=A+"/AndroidManifest.xml"
s=open(p).read()
if 'android:process=":loader"' not in s:
    a='<activity android:name=".AssetLoaderActivity" android:exported="true"'
    assert a in s
    open(p,"w").write(s.replace(a,a+'\n\t\tandroid:process=":loader"',1))

# --- mainui: Video Modes page ---------------------------------------------------
p=C+"/3rdparty/mainui_cpp/menus/VideoModes.cpp"
s=open(p).read()
if "csd_setres" not in s:
    a="\tCMenuTable\tvidList;"
    assert a in s
    s=s.replace(a,r'''	// CS-Droid: custom render resolution, applied by restarting the app
	CMenuField customW;
	CMenuField customH;
	CMenuYesNoMessageBox customMsgBox;
	char customMsg[128];
	int customApplyW, customApplyH;
	void PickMode();
	void ApplyCustom();
	void ApplyNative();
	void ConfirmCustom();
	bool CustomDiffers();

'''+a,1)
    s=s.replace('#include "SpinControl.h"','#include "SpinControl.h"\n#include "Field.h"',1)

    a="void CMenuVidModes::SetConfig( )\n{\n"
    assert a in s
    s=s.replace(a,r'''void CMenuVidModes::PickMode()
{
	// list entries look like "1280 x 720"; copy the numbers into the fields
	int row = vidList.GetCurrentIndex();
	if( row < 0 || row >= vidListModel.GetRows( ))
		return;

	int w = 0, h = 0;
	if( sscanf( vidListModel.GetText( row ), "%d%*[^0-9]%d", &w, &h ) == 2 && w > 0 && h > 0 )
	{
		char buf[16];
		snprintf( buf, sizeof( buf ), "%d", w );
		customW.SetBuffer( buf );
		snprintf( buf, sizeof( buf ), "%d", h );
		customH.SetBuffer( buf );
	}
}

bool CMenuVidModes::CustomDiffers()
{
	int w = atoi( customW.GetBuffer( ));
	int h = atoi( customH.GetBuffer( ));
	if( w < 160 || h < 120 )
		return false;
	customApplyW = w;
	customApplyH = h;
	return w != (int)EngFuncs::GetCvarFloat( "width" ) || h != (int)EngFuncs::GetCvarFloat( "height" );
}

void CMenuVidModes::ApplyCustom()
{
	if( !CustomDiffers( ))
	{
		SetConfig();
		return;
	}

	snprintf( customMsg, sizeof( customMsg ), L( "The game will close and reopen at %i x %i. Continue?" ), customApplyW, customApplyH );
	customMsgBox.Show();
}

void CMenuVidModes::ApplyNative()
{
	customApplyW = customApplyH = 0;
	snprintf( customMsg, sizeof( customMsg ), "%s", L( "The game will close and reopen at your screen's native resolution. Continue?" ));
	customMsgBox.Show();
}

void CMenuVidModes::ConfirmCustom()
{
	EngFuncs::ClientCmdF( false, "csd_setres %i %i\n", customApplyW, customApplyH );
}

'''+a,1)

    a="\ttestModeMsgBox.SetMessage( testModeMsg );"
    assert a in s
    s=s.replace(a,r'''	customW.szName = L( "Width" );
	customW.iMaxLength = 5;
	customW.bNumbersOnly = true;
	customW.SetRect( 360, 640, 120, 32 );
	customH.szName = L( "Height" );
	customH.iMaxLength = 5;
	customH.bNumbersOnly = true;
	customH.SetRect( 500, 640, 120, 32 );
	{
		char buf[16];
		snprintf( buf, sizeof( buf ), "%i", (int)EngFuncs::GetCvarFloat( "width" ));
		customW.SetBuffer( buf );
		snprintf( buf, sizeof( buf ), "%i", (int)EngFuncs::GetCvarFloat( "height" ));
		customH.SetBuffer( buf );
	}
	customMsg[0] = 0;
	customMsgBox.SetMessage( customMsg );
	customMsgBox.onPositive = VoidCb( &CMenuVidModes::ConfirmCustom );
	customMsgBox.Link( this );
	vidList.onChanged = VoidCb( &CMenuVidModes::PickMode );

'''+a,1)
    s=s.replace("vsync.SetCoord( 360, 670 );","vsync.SetCoord( 360, 700 );",1)
    a="AddButton( L( \"GameUI_Apply\" ), nullptr, PC_OK, VoidCb( &CMenuVidModes::SetConfig ) );"
    assert a in s
    s=s.replace(a,"AddButton( L( \"GameUI_Apply\" ), nullptr, PC_OK, VoidCb( &CMenuVidModes::ApplyCustom ) );\n\tAddButton( L( \"Reset resolution\" ), nullptr, PC_VID_MODES, VoidCb( &CMenuVidModes::ApplyNative ) );",1)
    a="\tAddItem( vidList );"
    assert a in s
    s=s.replace(a,a+"\n\tAddItem( customW );\n\tAddItem( customH );",1)
    open(p,"w").write(s)
PY
grep -c csd_setres xash3d-fwgs/engine/client/vid_common.c $C/3rdparty/mainui_cpp/menus/VideoModes.cpp

# 16. viewmodel FOV: new cvar r_viewmodel_fov (0 = same as world FOV, 40..130 = own FOV
# for the first-person weapon model only) + a slider in Options > Video.
# GL renderer only (that is what the app uses). The world FOV (default_fov) is untouched.
E="$E" C="$C" python3 - <<'PY'
import os
E=os.environ["E"]; C=os.environ["C"]
R="xash3d-fwgs/ref/gl/"

p=R+"gl_opengl.c"
s=open(p).read()
if "r_viewmodel_fov" not in s:
    a='CVAR_DEFINE_AUTO( gl_overbright,'
    assert a in s
    s=s.replace(a,'CVAR_DEFINE_AUTO( r_viewmodel_fov, "0", FCVAR_ARCHIVE, "viewmodel field of view, 0 = same as world, 40-130" );\n'+a,1)
    a="\tgEngfuncs.Cvar_RegisterVariable( &gl_overbright );"
    assert a in s
    s=s.replace(a,a+"\n\tgEngfuncs.Cvar_RegisterVariable( &r_viewmodel_fov );",1)
    open(p,"w").write(s)

p=R+"gl_local.h"
s=open(p).read()
if "r_viewmodel_fov" not in s:
    a="extern convar_t\tgl_overbright;"
    assert a in s
    s=s.replace(a,a+"\nextern convar_t\tr_viewmodel_fov;\nqboolean R_ViewModelProjection( matrix4x4 m );",1)
    open(p,"w").write(s)

p=R+"gl_rmain.c"
s=open(p).read()
if "R_ViewModelProjection" not in s:
    a="/*\n=============\nR_SetupModelviewMatrix\n=============\n*/"
    assert a in s
    s=s.replace(a,r'''/*
=============
R_ViewModelProjection

projection with its own FOV for the viewmodel; keeps the world's aspect.
false = feature off, keep the normal projection
=============
*/
qboolean R_ViewModelProjection( matrix4x4 m )
{
	float vf = r_viewmodel_fov.value;

	if( vf <= 0.0f || FBitSet( RI.rvp.flags, RF_DRAW_OVERVIEW ))
		return false;

	float tx = tan( RI.rvp.fov_x * M_PI_F / 360.0f );
	float ty = tan( RI.rvp.fov_y * M_PI_F / 360.0f );

	if( tx <= 0.0f || ty <= 0.0f )
		return false;

	vf = bound( 40.0f, vf, 130.0f );

	GLfloat zNear = 4.0f;
	GLfloat zFar = Q_max( 256.0f, RI.farClip );
	GLfloat xMax = zNear * tan( vf * M_PI_F / 360.0f );
	GLfloat yMax = xMax * ty / tx;

	if( tr.rotation & 1 )
		Matrix4x4_CreateProjection( m, yMax, -yMax, xMax, -xMax, zNear, zFar );
	else
		Matrix4x4_CreateProjection( m, xMax, -xMax, yMax, -yMax, zNear, zFar );

	return true;
}

'''+a,1)
    open(p,"w").write(s)

p=R+"gl_studio.c"
s=open(p).read()
if "R_ViewModelProjection" not in s:
    a="\tRI.currentmodel = RI.currententity->model;\n\n\tswitch( RI.currententity->model->type )\n\t{\n\tcase mod_alias:\n\t\tR_DrawAliasModel( RI.currententity );"
    assert a in s
    s=s.replace(a,"\tmatrix4x4 vmProj;\n\tqboolean vmFov = R_ViewModelProjection( vmProj );\n\n\tif( vmFov )\n\t{\n\t\tpglMatrixMode( GL_PROJECTION );\n\t\tGL_LoadMatrix( vmProj );\n\t\tpglMatrixMode( GL_MODELVIEW );\n\t}\n\n"+a,1)
    a="\t// restore depth range\n\tpglDepthRange( gldepthmin, gldepthmax );\n}"
    assert a in s
    s=s.replace(a,"\tif( vmFov )\n\t{\n\t\tpglMatrixMode( GL_PROJECTION );\n\t\tGL_LoadMatrix( RI.projectionMatrix );\n\t\tpglMatrixMode( GL_MODELVIEW );\n\t}\n\n"+a,1)
    open(p,"w").write(s)

# --- menu slider (Options > Video), right column under the preview image
p=C+"/3rdparty/mainui_cpp/menus/VideoOptions.cpp"
s=open(p).read()
if "r_viewmodel_fov" not in s:
    a="\tCMenuSlider\tbrightness;"
    assert a in s
    s=s.replace(a,a+"\n\tCMenuSlider\tviewmodelFov;\n\tCMenuPicButton\tresetFov;\n\tvoid ResetViewmodelFov( void );",1)
    a="\tdone.szName = L( \"GameUI_OK\" );"
    assert a in s
    s=s.replace(a,'''\tviewmodelFov.szName = L( "Viewmodel FOV (0 = default)" );
\tviewmodelFov.SetCoord( 390, 710 );
\tviewmodelFov.Setup( 0, 120, 5 );
\tviewmodelFov.onChanged = CMenuEditable::WriteCvarCb;

\tresetFov.szName = L( "Reset" );
\tresetFov.SetCoord( 610, 700 );
\tresetFov.SetPicture( PC_USE_DEFAULTS );
\tresetFov.onReleased = VoidCb( &CMenuVidOptions::ResetViewmodelFov );

'''+a,1)
    a="\tAddItem( brightness );"
    assert a in s
    s=s.replace(a,a+"\n\tAddItem( viewmodelFov );\n\tAddItem( resetFov );",1)
    a='void CMenuVidOptions::SaveAndPopMenu( void )'
    assert a in s
    s=s.replace(a,'''void CMenuVidOptions::ResetViewmodelFov( void )
{
\tviewmodelFov.SetCurrentValue( 0.0f );
\tviewmodelFov.WriteCvar();
}

'''+a,1)
    a='\tbrightness.LinkCvar( "brightness" );'
    assert a in s
    s=s.replace(a,a+'\n\tviewmodelFov.LinkCvar( "r_viewmodel_fov" );',1)
    open(p,"w").write(s)
PY
grep -c r_viewmodel_fov xash3d-fwgs/ref/gl/gl_opengl.c xash3d-fwgs/ref/gl/gl_local.h $C/3rdparty/mainui_cpp/menus/VideoOptions.cpp
grep -c R_ViewModelProjection xash3d-fwgs/ref/gl/gl_rmain.c xash3d-fwgs/ref/gl/gl_studio.c

# 17. smaller APK: leave out the Training Room maps + voice-overs (~5 MB compressed).
# Set SLIM_TRAINING=0 when running this script to keep them. The in-game "Training"
# button needs them; drop tr_*.bsp into Android/media/<pkg>/cstrike/maps to get it back.
if [ "${SLIM_TRAINING:-1}" = "1" ]; then
  rm -rf $A/assets/sound/training $A/assets/maps/tr_*.bsp
fi
# audio/gfx are already compressed; only skip the (useless) re-deflate of .xz-style data
du -sh $A/assets

# 18. no animations: menu window/banner transitions, button fade-out and the sliding
# console are all instant. Set NO_ANIM=0 when running this script to keep them.
if [ "${NO_ANIM:-1}" = "1" ]; then
C="$C" python3 - <<'PY'
import os
C=os.environ["C"]
M=C+"/3rdparty/mainui_cpp/controls/"

# menu open/close + banner slide: 200 ms -> 1 ms
p=M+"PicButton.h"
s=open(p).read()
old="#define TTT_PERIOD\t\t200.0f"
if old in s:
    open(p,"w").write(s.replace(old,"#define TTT_PERIOD\t\t1.0f",1))

# button highlight fade-out after the cursor leaves
p=M+"PicButton.cpp"
s=open(p).read()
old="int a = (512 - (uiStatic.realTime - m_iLastFocusTime)) >> 1;"
assert old in s
open(p,"w").write(s.replace(old,"int a = 0; // CS-Droid: no fade-out",1))

# console: appear/disappear at once instead of scrolling
p="xash3d-fwgs/engine/client/console.c"
s=open(p).read()
old="\tcon.showlines = Con_DestHeight();\n\n\tfloat lines_per_frame"
if old in s:
    s=s.replace(old,"\tcon.showlines = Con_DestHeight();\n\tcon.vislines = con.showlines; // CS-Droid: no slide animation\n\n\tfloat lines_per_frame",1)
    open(p,"w").write(s)
else:
    assert "no slide animation" in s
PY
grep -c "TTT_PERIOD.*1.0f" $C/3rdparty/mainui_cpp/controls/PicButton.h
grep -c "no slide animation" xash3d-fwgs/engine/client/console.c
fi

# 19. on-screen keyboard can be reopened after it was dismissed.
# When the Android keyboard is closed (back gesture / hide button) SDL stops text input
# by itself, but the engine and the menu still think it is running, so tapping the
# field again asked for nothing and the keyboard never came back until the field lost
# focus. Fix: (a) the engine asks SDL whether text input is really active and restarts
# it if not, (b) tapping the already-focused menu field requests the keyboard again.
C="$C" python3 - <<'PY'
import os
C=os.environ["C"]

p="xash3d-fwgs/engine/platform/platform.h"
s=open(p).read()
if "Platform_IsTextInputActive" not in s:
    a="static inline void Platform_EnableTextInput( qboolean enable, int x, int y, int w, int h ) { }\n#endif\n"
    assert a in s
    s=s.replace(a,a+"""
// CS-Droid: false when the platform closed text input behind the engine's back (Android keyboard dismissed)
#if XASH_SDL == 2 && !XASH_PSVITA
qboolean Platform_IsTextInputActive( void );
#else
static inline qboolean Platform_IsTextInputActive( void ) { return true; }
#endif
""",1)
    open(p,"w").write(s)

p="xash3d-fwgs/engine/platform/sdl2/in_sdl2.c"
s=open(p).read()
if "Platform_IsTextInputActive" not in s:
    a="\tSDL_SetTextInputRect( &rect );\n\tSDL_StartTextInput();\n}\n"
    assert a in s
    s=s.replace(a,a+"""
qboolean Platform_IsTextInputActive( void )
{
	return SDL_IsTextInputActive() == SDL_TRUE;
}
""",1)
    open(p,"w").write(s)

p="xash3d-fwgs/engine/client/input/in_keys.c"
s=open(p).read()
if "Platform_IsTextInputActive" not in s:
    a="if( enable_platform && ( !key_textinput_enabled || host.textmode != enable || force ))"
    assert a in s
    s=s.replace(a,"if( enable_platform && ( !key_textinput_enabled || host.textmode != enable || force || ( enable && !Platform_IsTextInputActive( ))))",1)
    open(p,"w").write(s)

p=C+"/3rdparty/mainui_cpp/controls/Field.cpp"
s=open(p).read()
if "reopens the on-screen keyboard" not in s:
    a="\t// clipboard paste\n\tif( UI::Key::IsInsert( key )"
    assert a in s
    s=s.replace(a,"""\t// CS-Droid: tapping the field that already has focus reopens the on-screen keyboard
\t// (it was dismissed; no focus event fires for a field that is focused already)
\tif( key == K_MOUSE1 && UI_CursorInRect( m_scPos, m_scSize ))
\t{
\t\tEngFuncs::SetTextInputRect( m_scPos.x, m_scPos.y, m_scSize.w, m_scSize.h );
\t\tUI_EnableTextInput( true );
\t}

"""+a,1)
    open(p,"w").write(s)
PY
grep -c Platform_IsTextInputActive xash3d-fwgs/engine/platform/platform.h xash3d-fwgs/engine/platform/sdl2/in_sdl2.c xash3d-fwgs/engine/client/input/in_keys.c
grep -c "reopens the on-screen keyboard" $C/3rdparty/mainui_cpp/controls/Field.cpp

# 20. touch layout (control preset) no longer silently changes.
# Some presets (e.g. cs16 psvita.cfg) contain `touch_config_file "touch_presets/..."`.
# After applying one, every later save of the layout overwrote the preset file itself,
# so the next time it was picked the layout came back different. Saves now always go
# to touch_profiles/<name> (copy).cfg, never into touch_presets/.
python3 - <<'PY'
p="xash3d-fwgs/engine/client/input/in_touch.c"
s=open(p).read()
if "never write into touch_presets" not in s:
    a="\tCon_DPrintf( \"%s: %s\\n\", __func__, touch_config_file.string );\n\n\tQ_snprintf( newconfigfile"
    assert a in s
    s=s.replace(a,"""\t// CS-Droid: never write into touch_presets, redirect to a profile copy
\tif( !Q_strnicmp( touch_config_file.string, \"touch_presets/\", 14 ))
\t{
\t\tstring base, copyname;

\t\tCOM_FileBase( touch_config_file.string, base, sizeof( base ));
\t\tQ_snprintf( copyname, sizeof( copyname ), \"touch_profiles/%s (copy).cfg\", base );
\t\tCvar_DirectSet( &touch_config_file, copyname );
\t}

"""+a,1)
    open(p,"w").write(s)
PY
grep -c "never write into touch_presets" xash3d-fwgs/engine/client/input/in_touch.c

# 21. loader activity must survive rotation (sensorLandscape flips between the two
# landscape modes). Without configChanges Android recreated it, which started a
# SECOND asset-copy thread on the same files and leaked the progress dialog.
python3 - <<PY
import re
p="$A/AndroidManifest.xml"
s=open(p).read()
m=re.search(r'<activity android:name="\.AssetLoaderActivity".*?>', s, re.S)
assert m
if 'configChanges' not in m.group(0):
    tag=m.group(0)
    new=tag[:-1]+'\n\t\tandroid:configChanges="orientation|screenSize|smallestScreenSize|screenLayout|keyboardHidden|uiMode">'
    open(p,"w").write(s.replace(tag,new,1))
PY
grep -c 'configChanges' $A/AndroidManifest.xml

# 23. viewmodel FOV slider: one continuous 40-170 range (no 1-39 dead zone, higher max).
# "Reset" puts the cvar back to 0 (= same as the world FOV).
python3 - <<PY
C="$C"
p=C+"/3rdparty/mainui_cpp/menus/VideoOptions.cpp"
s=open(p).read()
if "viewmodelFov.Setup( 40, 170, 5 )" not in s:
    a='viewmodelFov.Setup( 0, 120, 5 );'
    assert a in s
    s=s.replace(a,'viewmodelFov.Setup( 40, 170, 5 );',1)
    a='viewmodelFov.szName = L( "Viewmodel FOV (0 = default)" );'
    assert a in s
    s=s.replace(a,'viewmodelFov.szName = L( "Viewmodel FOV (Reset = default)" );',1)
    a="\tviewmodelFov.SetCurrentValue( 0.0f );\n\tviewmodelFov.WriteCvar();\n"
    assert a in s
    s=s.replace(a,'\tviewmodelFov.SetCurrentValue( 40.0f );\n\tEngFuncs::CvarSetValue( "r_viewmodel_fov", 0.0f );\n',1)
    open(p,"w").write(s)
p="xash3d-fwgs/ref/gl/gl_rmain.c"
s=open(p).read()
if "bound( 40.0f, vf, 170.0f )" not in s:
    a="vf = bound( 40.0f, vf, 130.0f );"
    assert a in s
    s=s.replace(a,"vf = bound( 40.0f, vf, 170.0f );",1)
    open(p,"w").write(s)
PY
grep -c "Setup( 40, 170, 5 )" $C/3rdparty/mainui_cpp/menus/VideoOptions.cpp
grep -c "170.0f" xash3d-fwgs/ref/gl/gl_rmain.c

# 24. csd_setres needs BOTH numbers (1280 0 used to become 1280x120)
python3 - <<'PY'
p="xash3d-fwgs/engine/client/vid_common.c"
s=open(p).read()
if "csd_setres needs both" not in s:
    a="\tif( w > 0 || h > 0 )\n\t{\n\t\tw = bound( 160, w, 8192 );\n\t\th = bound( 120, h, 8192 );\n\t}\n\telse w = h = 0;\n"
    assert a in s
    s=s.replace(a,"\tif( w > 0 && h > 0 )\n\t{\n\t\tw = bound( 160, w, 8192 );\n\t\th = bound( 120, h, 8192 );\n\t}\n\telse if( w > 0 || h > 0 || w < 0 || h < 0 )\n\t{\n\t\t// csd_setres needs both width and height, or 0 0 for native\n\t\tCon_Printf( S_USAGE \"csd_setres <width> <height>  (0 0 = native)\\n\" );\n\t\treturn;\n\t}\n\telse w = h = 0;\n",1)
    open(p,"w").write(s)
PY
grep -c "csd_setres needs both" xash3d-fwgs/engine/client/vid_common.c

# 25. autoexec.cfg in the cstrike folder runs on every start (after config.cfg and userconfig.d)
python3 - <<'PY'
p="xash3d-fwgs/engine/common/host.c"
s=open(p).read()
if "autoexec.cfg" not in s:
    a='\t\tCbuf_AddText( "userconfigd\\n" );\n\t\tCbuf_Execute();\n'
    assert a in s
    s=s.replace(a,a+'\n\t\t// CS-Droid: cstrike/autoexec.cfg\n\t\tif( FS_FileExists( "autoexec.cfg", false ))\n\t\t{\n\t\t\tCbuf_AddText( "exec autoexec.cfg\\n" );\n\t\t\tCbuf_Execute();\n\t\t}\n',1)
    open(p,"w").write(s)
PY
grep -c "autoexec.cfg" xash3d-fwgs/engine/common/host.c

# 19. touch UI stays native-shaped under a stretched custom resolution.
# Layout fractions are already resolution independent, but a few things were still
# sized from the *buffer* aspect, so they stretched and snapped to a different grid
# at a custom resolution: the editor grid / snapping (buttons jumped when edited or
# rounded), text and glyph textures, and the editor's close button.
# All switched to Touch_ShapeAspect() (== Touch_AspectRatio() when no override).
python3 - <<'PY'
p="xash3d-fwgs/engine/client/input/in_touch.c"
s=open(p).read()
if "CS-Droid: native-shaped" not in s:
    def rep(a,b):
        global s
        assert s.count(a)==1,(a,s.count(a))
        s=s.replace(a,b)
    rep("float grid_count_y = touch_grid_count.value * Touch_AspectRatio();",
        "float grid_count_y = touch_grid_count.value * Touch_ShapeAspect(); // CS-Droid: native-shaped grid")
    rep("SCRN_WIDTH( width ), SCRN_WIDTH( height ),",
        "SCRN_WIDTH( width ), SCRN_WIDTH( height ) * ( Touch_AspectRatio() / Touch_ShapeAspect() ),")
    rep("size / Touch_AspectRatio();", "size / Touch_ShapeAspect();")
    rep("float x = 0.1f * (Touch_AspectRatio());", "float x = 0.1f * (Touch_ShapeAspect());")
    open(p,"w").write(s)
PY
grep -c "Touch_ShapeAspect" xash3d-fwgs/engine/client/input/in_touch.c

# 21. viewmodel FOV: muzzle flashes floated away from the gun.
# The flash is a separate sprite placed at the viewmodel's muzzle attachment, but it was
# projected with the normal world FOV while the gun uses r_viewmodel_fov. Sprites that sit
# on the viewmodel's attachments (sprites/muzzleflash*) now use the viewmodel projection too.
python3 - <<'PY'
p="xash3d-fwgs/ref/gl/gl_sprite.c"
s=open(p).read()
if "R_DrawSpriteModelInternal" not in s:
    a="void R_DrawSpriteModel( cl_entity_t *e )\n{"
    assert s.count(a)==1
    s=s.replace(a,r'''static void R_DrawSpriteModelInternal( cl_entity_t *e );

void R_DrawSpriteModel( cl_entity_t *e )
{
	matrix4x4 vmProj;
	qboolean vmFov = false;

	// muzzle flash sitting on one of the viewmodel's attachments: draw it with the viewmodel projection
	if( e->model && tr.viewent && !Q_strncmp( e->model->name, "sprites/muzzleflash", 19 ))
	{
		for( int i = 0; i < 4 && !vmFov; i++ )
		{
			float dx = e->origin[0] - tr.viewent->attachment[i][0];
			float dy = e->origin[1] - tr.viewent->attachment[i][1];
			float dz = e->origin[2] - tr.viewent->attachment[i][2];

			if( dx * dx + dy * dy + dz * dz < 36.0f )
				vmFov = R_ViewModelProjection( vmProj );
		}
	}

	if( vmFov )
	{
		pglMatrixMode( GL_PROJECTION );
		GL_LoadMatrix( vmProj );
		pglMatrixMode( GL_MODELVIEW );
	}

	R_DrawSpriteModelInternal( e );

	if( vmFov )
	{
		pglMatrixMode( GL_PROJECTION );
		GL_LoadMatrix( RI.projectionMatrix );
		pglMatrixMode( GL_MODELVIEW );
	}
}

static void R_DrawSpriteModelInternal( cl_entity_t *e )
{''',1)
    open(p,"w").write(s)
PY
grep -c R_DrawSpriteModelInternal xash3d-fwgs/ref/gl/gl_sprite.c

# 20. crosshair missing at custom resolutions <= 640 px wide (e.g. 555x555).
# With cl_crosshair_size "auto" the client only picked a scale base for widths > 640,
# so at 640 and below it stayed at its initial -1. The crosshair length/distance were
# then divided by -1 and came out negative = nothing drawn. Use 640 as the base and
# never scale by a non-positive base.
C="$C" python3 - <<'PY'
import os
p=os.environ["C"]+"/cl_dll/ammo.cpp"
s=open(p).read()
if "CS-Droid: crosshair base" not in s:
    a="\t\t}\n\t\tbreak;\n\tcase 1:\n\t\tm_iCrosshairScaleBase = 1024;"
    assert s.count(a)==1
    s=s.replace(a,"\t\t}\n\t\telse\n\t\t\tm_iCrosshairScaleBase = 640; // CS-Droid: crosshair base (was left at -1 for width <= 640)\n\t\tbreak;\n\tcase 1:\n\t\tm_iCrosshairScaleBase = 1024;",1)
    a="if ( ScreenWidth != m_iCrosshairScaleBase )"
    assert s.count(a)==1
    s=s.replace(a,"if ( m_iCrosshairScaleBase > 0 && ScreenWidth != m_iCrosshairScaleBase )",1)
    open(p,"w").write(s)
PY
grep -c "CS-Droid: crosshair base" $C/cl_dll/ammo.cpp
