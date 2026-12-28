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
APP_ID="com.goldclient.mobile"
APP_NAME="Goldclient Mobile"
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
    s=s.replace(a,"AddButton( L( \"GameUI_Apply\" ), nullptr, PC_OK, VoidCb( &CMenuVidModes::ApplyCustom ) );\n\tAddButton( L( \"Native resolution\" ), nullptr, PC_VID_MODES, VoidCb( &CMenuVidModes::ApplyNative ) );",1)
    a="\tAddItem( vidList );"
    assert a in s
    s=s.replace(a,a+"\n\tAddItem( customW );\n\tAddItem( customH );",1)
    open(p,"w").write(s)
PY
grep -c csd_setres xash3d-fwgs/engine/client/vid_common.c $C/3rdparty/mainui_cpp/menus/VideoModes.cpp

# 16. smaller APK: drop the training (tutorial) maps and their voice-overs from the
# bundled extras. They are only used by the tr_* training maps, ~10 MB uncompressed.
# (Radio voice-overs, shell textures and controller db are kept: gameplay uses them.)
rm -f $A/assets/maps/tr_*.bsp
rm -rf $A/assets/sound/training
rmdir $A/assets/maps 2>/dev/null || true
echo "extras after trim:"; du -sh $A/assets | cut -f1

# 17. remove menu entries that are not used on this build:
#   - main menu: New Game / Training / World Map (single-player), Custom Game, View Readme, Previews
#   - options: the "Joystick" (gamepad -> gyro) page and "Input devices" page
# The menus stay in the code; they are just not reachable from the buttons any more.
# (Credits and the Zoo test page have no button, only console commands, so nothing to remove.)
python3 - <<PY
import re
m="$C/3rdparty/mainui_cpp/menus/"
def edit(f, pairs):
    s=open(m+f).read()
    for a,b in pairs:
        assert a in s, (f, a[:60])
        s=s.replace(a,b,1)
    open(m+f,"w").write(s)

edit("Main.cpp",[
 ("\tbShowNewGame = !mpOnly && hasStartMap;", "\tbShowNewGame = false;"),
 ("\tbShowHazardCourse = bTrainMap;", "\tbShowHazardCourse = false;"),
 ("\telse bCustomGame = false;", "\telse bCustomGame = false;\n\tbCustomGame = false;"),
 ("\tif( UI_IsCZDS( ))\n\t\tAddItem( worldMap );\n\n", ""),
 ("\tAddItem( readme );\n\tAddItem( previews );\n", ""),
 ("\tpreviews.SetCoord( hoffset, previews_voffset );\n", ""),
 ("\tint yoffset = previews_voffset - ygap;\n\n\treadme.SetCoord( hoffset, yoffset );\n\tyoffset -= ygap;\n", "\tint yoffset = previews_voffset;\n"),
 ("\tif( UI_IsCZDS( ))\n\t{\n\t\tworldMap.SetCoord( hoffset, yoffset );\n\t\tyoffset -= ygap;\n\t}\n\n", ""),
])
s=open(m+"Controls.cpp").read()
s,n=re.subn(r"\tAddButton\( L\( \"GameUI_Joystick\" \)[^\n]*UI_GamePad_Menu \);\n","",s)
assert n==1
open(m+"Controls.cpp","w").write(s)
edit("AdvancedControls.cpp",[("\tAddItem( inputDev );\n","")])
PY

# 18. stretch the chosen resolution over the whole screen, like CS 1.6 on a PC.
# The surface stays at the device's NATIVE size (no Android bilinear stretch).
# The engine is told its video size is the chosen one (e.g. 800x600): the 3D view,
# HUD, menus and touch buttons are all drawn at that size into the engine's screen
# render target, which is then blown up over the WHOLE window (no black bars)
# with nearest-neighbour filtering (gl_fbo_nearest 1) or smooth (gl_fbo_nearest 0).
# Java passes the chosen size as "-csdw W -csdh H" (0/absent = native, off).
python3 - <<PY
import re
# --- engine: report the chosen size as the render size, keep window size native ---
p="xash3d-fwgs/engine/platform/sdl2/vid_sdl2.c"
s=open(p).read()
if "-csdw" not in s:
    a="\tVID_SetDisplayTransform( &render_w, &render_h );\n\tR_SaveVideoMode("
    assert a in s
    s=s.replace(a,"""\tVID_SetDisplayTransform( &render_w, &render_h );
#if XASH_ANDROID
\t// CS-Droid: chosen resolution (-csdw/-csdh) becomes the render size; window stays native
\t{
\t\tstatic int csd_w = -1, csd_h = 0;
\t\tif( csd_w < 0 )
\t\t{
\t\t\tchar b[16];
\t\t\tcsd_w = csd_h = 0;
\t\t\tif( Sys_GetParmFromCmdLine( "-csdw", b )) csd_w = Q_atoi( b );
\t\t\tif( Sys_GetParmFromCmdLine( "-csdh", b )) csd_h = Q_atoi( b );
\t\t}
\t\tif( csd_w >= 160 && csd_h >= 120 )
\t\t{
\t\t\tint cw = csd_w, ch = csd_h;
\t\t\tif(( render_w < render_h ) != ( cw < ch ))
\t\t\t{
\t\t\t\tint t = cw;
\t\t\t\tcw = ch;
\t\t\t\tch = t;
\t\t\t}
\t\t\tif( cw <= render_w && ch <= render_h )
\t\t\t{
\t\t\t\trender_w = cw;
\t\t\t\trender_h = ch;
\t\t\t}
\t\t}
\t}
#endif
\tR_SaveVideoMode(""",1)
    open(p,"w").write(s)

# --- ref_gl: force the screen render target and present it over the whole window ---
p="xash3d-fwgs/ref/gl/gl_opengl.c"
s=open(p).read()
s=s.replace('gl_fbo_nearest, "0"','gl_fbo_nearest, "1"',1)
open(p,"w").write(s)

p="xash3d-fwgs/ref/gl/gl_fbo.c"
s=open(p).read()
if "CSD_GetStretch" not in s:
    a="/*\n================\nGL_CheckRenderTargets\n"
    assert a in s
    s=s.replace(a,"""// CS-Droid: when the engine renders at a smaller size than the real window,
// give the real window size so the screen target can be stretched over all of it
static qboolean CSD_GetStretch( int *dw, int *dh )
{
	int ww = (int)gEngfuncs.pfnGetCvarFloat( "width" );
	int wh = (int)gEngfuncs.pfnGetCvarFloat( "height" );

	if( tr.rotation & 1 )
	{
		int t = ww;
		ww = wh;
		wh = t;
	}

	if( ww <= 0 || wh <= 0 || gpGlobals->width <= 0 || gpGlobals->height <= 0 )
		return false;

	if( ww == gpGlobals->width && wh == gpGlobals->height )
		return false;

	*dw = ww;
	*dh = wh;
	return true;
}

"""+a,1)
    a="\tif( !wanted || !GL_Support( GL_FRAMEBUFFER_OBJECT_EXT ))\n\t{\n\t\tGL_FreeRenderTargets();"
    assert a in s
    s=s.replace(a,"\t{\n\t\tint csd_dw, csd_dh;\n\t\tif( CSD_GetStretch( &csd_dw, &csd_dh ))\n\t\t\twanted = true;\n\t}\n\n"+a,1)
    a="""	if( GL_Support( GL_FRAMEBUFFER_BLIT_EXT ))
	{
		GL_BlitTarget( screen, 0, tr.offset_x, tr.offset_y, screen->width, screen->height, GL_NEAREST );
		pglBindFramebuffer( GL_FRAMEBUFFER, 0 );
	}
	else
	{
		pglBindFramebuffer( GL_FRAMEBUFFER, 0 );
		GL_DrawTargetQuad( screen, tr.offset_x, tr.offset_y, screen->width, screen->height, GL_NEAREST );
	}"""
    assert a in s
    s=s.replace(a,"""	int dx = tr.offset_x, dy = tr.offset_y, dw = screen->width, dh = screen->height;
	GLint filter = GL_NEAREST;

	if( CSD_GetStretch( &dw, &dh ))
	{
		dx = dy = 0;
		filter = gl_fbo_nearest.value ? GL_NEAREST : GL_LINEAR;
	}

	if( GL_Support( GL_FRAMEBUFFER_BLIT_EXT ))
	{
		GL_BlitTarget( screen, 0, dx, dy, dw, dh, filter );
		pglBindFramebuffer( GL_FRAMEBUFFER, 0 );
	}
	else
	{
		pglBindFramebuffer( GL_FRAMEBUFFER, 0 );
		GL_DrawTargetQuad( screen, dx, dy, dw, dh, filter );
	}""",1)
    open(p,"w").write(s)

# --- Java: native-size surface; pass chosen size as -csdw/-csdh (+ native touch aspect) ---
p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
a="mSurface.getHolder().setFixedSize(fw, fh);"
if a in s:
    s=s.replace(a,"// stretch mode: the surface stays at native size, the engine renders at fw x fh and stretches it",1)
for a in ['argv += " +set touch_native_aspect " + na;',
          'argv += " +set csd_scene_w " + cfw + " +set csd_scene_h " + cfh;']:
    if a in s:
        s=s.replace(a,'argv += " +set touch_native_aspect " + na + " -csdw " + cfw + " -csdh " + cfh;',1)
        break
assert "-csdw" in s and "setFixedSize(fw, fh)" not in s
open(p,"w").write(s)

# --- menu: the size boxes show the engine's render size (vid_width/vid_height) ---
p="$C/3rdparty/mainui_cpp/menus/VideoModes.cpp"
s=open(p).read()
s=re.sub(r'\(int\)\( EngFuncs::GetCvarFloat\( "csd_scene_([wh])" \) >= 64 \? EngFuncs::GetCvarFloat\( "csd_scene_[wh]" \) : EngFuncs::GetCvarFloat\( "(width|height)" \)\)',
         lambda m: '(int)EngFuncs::GetCvarFloat( "%s" )' % ("vid_width" if m.group(1)=="w" else "vid_height"), s)
s=s.replace('GetCvarFloat( "width" )','GetCvarFloat( "vid_width" )').replace('GetCvarFloat( "height" )','GetCvarFloat( "vid_height" )')
open(p,"w").write(s)
PY
grep -c "csdw" xash3d-fwgs/engine/platform/sdl2/vid_sdl2.c $E/app/src/main/java/su/xash/engine/XashActivity.java
grep -c CSD_GetStretch xash3d-fwgs/ref/gl/gl_fbo.c

# 19. fps_max that actually works.
# (a) the engine ignored fps_max whenever vsync was on, so the game ran at the
#     display refresh rate. fps_max is now always honoured, and vsync is only used
#     when fps_max is 0 (a vsync-locked swap would fight the cap and judder).
# (b) a value set in the game's own startup scripts (valve.rc/userconfig/autoexec)
#     could override the saved one on every launch. The saved fps_max is also written
#     to csd_late.cfg, which runs after all of those at startup.
python3 - <<PY
p="xash3d-fwgs/engine/common/host.c"
s=open(p).read()
if "csd_late" not in s:
    a="\t\tfps = gl_vsync.value ? MAX_FPS_HARD : host_maxfps.value;\n"
    assert a in s
    s=s.replace(a,"\t\t// CS-Droid: fps_max is always honoured; unlimited (0) only falls back to vsync\n\t\tfps = host_maxfps.value;\n\t\tif( fps <= 0.0 && gl_vsync.value )\n\t\t\tfps = MAX_FPS_HARD;\n",1)
    a="""		if( gl_vsync.value )
			fps = max_fps;
		else
		{
			fps = host_maxfps.value;
			if( fps == 0.0 )
				fps = max_fps;

			fps = bound( MIN_FPS, fps, max_fps );
		}
"""
    assert a in s
    s=s.replace(a,"""		fps = host_maxfps.value;
		if( fps == 0.0 )
			fps = max_fps;

		fps = bound( MIN_FPS, fps, max_fps );
""",1)
    a="""		Cbuf_AddText( "userconfigd\\\\n" );
		Cbuf_Execute();
"""
    assert a in s
    s=s.replace(a,a+"""#if XASH_ANDROID
		// CS-Droid: re-apply the saved fps_max after the game's own startup scripts
		Cbuf_AddText( "exec csd_late.cfg\\\\n" );
		Cbuf_Execute();
#endif
""",1)
    open(p,"w").write(s)

p="xash3d-fwgs/engine/common/con_utils.c"
s=open(p).read()
if "csd_late" not in s:
    a='\tif( !clgame.hInstance || Sys_CheckParm( "-nowriteconfig" ) ) return;\n'
    assert a in s
    s=s.replace(a,"""#if XASH_ANDROID
	// CS-Droid: last-applied fps_max, executed after the game's startup scripts
	{
		file_t *lf = FS_Open( "csd_late.cfg", "w", false );
		if( lf )
		{
			FS_Printf( lf, "fps_max \\\\"%g\\\\"\\\\n", host_maxfps.value );
			FS_Close( lf );
		}
	}
#endif
"""+a,1)
    open(p,"w").write(s)

p="xash3d-fwgs/engine/platform/sdl2/vid_sdl2.c"
s=open(p).read()
if "csd_vsync" not in s:
    a="""	if( FBitSet( gl_vsync.flags, FCVAR_CHANGED ))
	{
		ClearBits( gl_vsync.flags, FCVAR_CHANGED );

		if( SDL_GL_SetSwapInterval( gl_vsync.value ) < 0 )
			Con_Reportf( S_ERROR  "SDL_GL_SetSwapInterval: %s\\\\n", SDL_GetError( ));
	}
"""
    assert a in s
    s=s.replace(a,"""	// CS-Droid: vsync only when fps_max is 0, otherwise the cap decides the frame rate
	static int csd_vsync = -1;
	int want = ( gl_vsync.value && host_maxfps.value <= 0.0f ) ? 1 : 0;

	ClearBits( gl_vsync.flags, FCVAR_CHANGED );

	if( want != csd_vsync )
	{
		csd_vsync = want;

		if( SDL_GL_SetSwapInterval( want ) < 0 )
			Con_Reportf( S_ERROR  "SDL_GL_SetSwapInterval: %s\\\\n", SDL_GetError( ));
	}
""",1)
    open(p,"w").write(s)
PY
grep -c csd_late xash3d-fwgs/engine/common/host.c xash3d-fwgs/engine/common/con_utils.c
grep -c csd_vsync xash3d-fwgs/engine/platform/sdl2/vid_sdl2.c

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


# score button: hold to show the scoreboard, keep moving.
# "scoreboard" opens a full-screen overlay that blocks the movement stick; "+showscores"
# is held like +attack. Fix the shipped layouts, the presets and the client's built-in
# default (the loader also fixes layouts already saved on the phone).
sed -i 's|touch_addbutton "score" \("[^"]*"\) "scoreboard"|touch_addbutton "score" \1 "+showscores"|' $A/assets/touch.cfg $A/assets/touch_presets/*.cfg
sed -i 's|"touch/gfx/score", "scoreboard"|"touch/gfx/score", "+showscores"|' $C/cl_dll/cdll_int.cpp
grep -c '+showscores' $A/assets/touch.cfg $C/cl_dll/cdll_int.cpp || true

# particles: don't send quads that can't be seen to the GL layer (behind the camera,
# or already fully faded). They are still thought, so lifetime and movement don't change.
python3 - <<'PY'
p = "xash3d-fwgs/ref/gl/gl_rpart.c"
s = open(p).read()
a = """\t\t\tfloat size = partsize; // get initial size of particle

\t\t\t// scale up to keep particles from disappearing
\t\t\tsize += (p->org[0] - RI.rvp.vieworigin[0]) * RI.cull_vforward[0];
\t\t\tsize += (p->org[1] - RI.rvp.vieworigin[1]) * RI.cull_vforward[1];
\t\t\tsize += (p->org[2] - RI.rvp.vieworigin[2]) * RI.cull_vforward[2];
"""
b = """\t\t\tfloat size = partsize; // get initial size of particle

\t\t\t// scale up to keep particles from disappearing
\t\t\tfloat dist = (p->org[0] - RI.rvp.vieworigin[0]) * RI.cull_vforward[0]
\t\t\t\t+ (p->org[1] - RI.rvp.vieworigin[1]) * RI.cull_vforward[1]
\t\t\t\t+ (p->org[2] - RI.rvp.vieworigin[2]) * RI.cull_vforward[2];

\t\t\t// CS-Droid: the quad faces the camera, so behind it none of it is visible
\t\t\tif( dist < 0.0f )
\t\t\t{
\t\t\t\tgEngfuncs.CL_ThinkParticle( frametime, p );
\t\t\t\tcontinue;
\t\t\t}

\t\t\tsize += dist;
"""
assert s.count(a) == 1
s = s.replace(a, b, 1)
a = """\t\t\t\talpha = 255;

\t\t\tpglColor4ub("""
b = """\t\t\t\talpha = 255;

\t\t\t// CS-Droid: fully faded, nothing to draw
\t\t\tif( alpha <= 0 )
\t\t\t{
\t\t\t\tgEngfuncs.CL_ThinkParticle( frametime, p );
\t\t\t\tcontinue;
\t\t\t}

\t\t\tpglColor4ub("""
assert s.count(a) == 1
s = s.replace(a, b, 1)
open(p, "w").write(s)
PY
grep -q "fully faded" xash3d-fwgs/ref/gl/gl_rpart.c

# radar lag: the client got the local player's entity origin, which is interpolated cl_interp
# seconds in the past, while the camera uses the predicted origin. Give the client the predicted
# one (what the GoldSrc engine does), so the radar moves with the view.
python3 - <<'PY'
p = "xash3d-fwgs/engine/client/cl_main.c"
s = open(p).read()
a = "\tclient_data_t\tcdat =\n\t{\n\t\t.viewangles = Vec3( cl.viewangles ),\n\t\t.origin = Vec3( clgame.entities[cl.viewentity].origin ),\n"
b = ("\t// CS-Droid: predicted origin while looking through our own eyes, not the delayed entity origin\n"
     "\tconst float *cdorg = ( cl.viewentity == cl.playernum + 1 ) ? cl.simorg : clgame.entities[cl.viewentity].origin;\n\n"
     "\tclient_data_t\tcdat =\n\t{\n\t\t.viewangles = Vec3( cl.viewangles ),\n\t\t.origin = Vec3( cdorg ),\n")
assert s.count(a) == 1
open(p, "w").write(s.replace(a, b, 1))
PY
grep -q "cdorg" xash3d-fwgs/engine/client/cl_main.c

# movement joystick under the finger, only while moving. The engine default is 0 (hidden),
# which is what you get whenever no layout sets it.
sed -i 's/touch_move_indicator, "0\.0"/touch_move_indicator, "3"/' xash3d-fwgs/engine/client/input/in_touch.c
grep -q 'touch_move_indicator, "3"' xash3d-fwgs/engine/client/input/in_touch.c

# default: smooth scaling (no blocky pixels); texture defaults stay at engine stock
sed -i 's/gl_fbo_nearest, "1"/gl_fbo_nearest, "0"/' xash3d-fwgs/ref/gl/gl_opengl.c
grep -c 'gl_fbo_nearest, "0"' xash3d-fwgs/ref/gl/gl_opengl.c
# 25. crosshair: snipers + very small
C="$C" python3 - <<'PY'
import os,re
C=os.environ["C"]
def edit(p,pairs):
    s=open(p).read()
    orig=s
    for pat,rep,mk in pairs:
        if mk in orig:
            continue
        r=re.compile(pat)
        assert len(r.findall(s))==1,(p,pat[:40])
        s=r.sub(lambda m:rep.replace("\\g<0>",m.group(0)),s,1)
    open(p,"w").write(s)
edit(C+"/cl_dll/ammo.cpp",[
 (r'if \( weaponid == WEAPON_AWP\s*\|\|\s*weaponid == WEAPON_SCOUT\s*\|\|\s*weaponid == WEAPON_SG550\s*\|\|\s*weaponid == WEAPON_G3SG1 \)\s*return;',
  'if ( ( weaponid == WEAPON_AWP || weaponid == WEAPON_SCOUT || weaponid == WEAPON_SG550 || weaponid == WEAPON_G3SG1 ) && gHUD.m_iFOV <= 40 )\n\t\treturn;',
  'gHUD.m_iFOV <= 40'),
 (r'if\( size > 3 \)', 'if( size > 4 )', 'verysmall'),
 (r'else if\(\s*!stricmp\(\s*m_pClCrosshairSize->string,\s*"large"\s*\)\s*\)\s*\{\s*size = 3;\s*\}',
  '\\g<0>\n\telse if( !stricmp( m_pClCrosshairSize->string, "verysmall" ))\n\t{\n\t\tsize = 4;\n\t}', 'verysmall'),
 (r'case 3:\s*default:\s*m_iCrosshairScaleBase = 640;',
  'case 4:\n\t\tm_iCrosshairScaleBase = 3072;\n\t\tbreak;\n\tcase 3:\n\tdefault:\n\t\tm_iCrosshairScaleBase = 640;', 'verysmall'),
])
edit(C+"/3rdparty/mainui_cpp/menus/Crosshair.cpp",[
 (r'\{ "auto", "small", "medium", "large" \}', '{ "auto", "small", "medium", "large", "verysmall" }', 'verysmall'),
 (r'L\( "GameUI_Large" \) \}', 'L( "GameUI_Large" ), L( "Very small" ) }', 'verysmall'),
 (r'case 3:\s*length = 30;\s*break;', '\\g<0>\n\tcase 4:\n\t\tlength = 5;\n\t\tbreak;', 'verysmall'),
])
PY
grep -c "gHUD.m_iFOV <= 40" $C/cl_dll/ammo.cpp
grep -c verysmall $C/cl_dll/ammo.cpp $C/3rdparty/mainui_cpp/menus/Crosshair.cpp

# 26. viewmodel fov (cvar viewmodel_fov + slider in Options > Advanced)
C="$C" python3 - <<'PY'
import os,re
C=os.environ["C"]
def rep(p,pairs):
    s=open(p).read()
    for a,b in pairs:
        assert s.count(a)==1,(p,a[:50])
        s=s.replace(a,b,1)
    open(p,"w").write(s)

rep(C+"/cl_dll/hud.cpp",[
 ('cl_righthand = CVAR_CREATE( "cl_righthand", "1", FCVAR_ARCHIVE );',
  'cl_righthand = CVAR_CREATE( "cl_righthand", "1", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );'),
])

p=C+"/cl_dll/StudioModelRenderer.cpp"
s=open(p).read()
helper='''
// scale the viewmodel sideways around the eye: same look as a different FOV
static void ApplyViewModelFov( float m[3][4] )
{
	float vmfov = gEngfuncs.pfnGetCvarFloat( "viewmodel_fov" );
	float fov = (float)gHUD.m_iFOV;
	if ( vmfov < 30.0f || vmfov > 150.0f || fov < 60.0f )
		return;
	float k = tanf( fov * 0.5f * 3.14159265f / 180.0f ) / tanf( vmfov * 0.5f * 3.14159265f / 180.0f );
	if ( k > 0.999f && k < 1.001f )
		return;
	float eye[3], up[3], right[3], vpn[3];
	IEngineStudio.GetViewInfo( eye, up, right, vpn );
	float o[3] = { m[0][3] - eye[0], m[1][3] - eye[1], m[2][3] - eye[2] };
	for ( int c = 0; c < 4; c++ )
	{
		float v[3];
		if ( c < 3 ) { v[0] = m[0][c]; v[1] = m[1][c]; v[2] = m[2][c]; }
		else { v[0] = o[0]; v[1] = o[1]; v[2] = o[2]; }
		float r = right[0]*v[0] + right[1]*v[1] + right[2]*v[2];
		float u = up[0]*v[0] + up[1]*v[1] + up[2]*v[2];
		for ( int a = 0; a < 3; a++ )
		{
			v[a] += ( k - 1.0f ) * ( right[a] * r + up[a] * u );
			m[a][c] = ( c < 3 ) ? v[a] : v[a] + eye[a];
		}
	}
}

'''
pat=re.compile(r'\nvoid CStudioModelRenderer::StudioSetupBones\s*\(')
assert len(pat.findall(s))==1
s=pat.sub(lambda m:helper+m.group(0),s,1)
a='ConcatTransforms((*m_protationmatrix), bonematrix, (*m_pbonetransform)[i]);'
# the line appears in more than one function: patch the first one inside StudioSetupBones
f=s.index('void CStudioModelRenderer::StudioSetupBones')
i=s.index(a,f)
assert 'bIsViewModel' in s[f:i]
s=s[:i]+a+'\n\t\t\t\tif( bIsViewModel )\n\t\t\t\t\tApplyViewModelFov( (*m_pbonetransform)[i] );'+s[i+len(a):]
open(p,"w").write(s)

rep(C+"/3rdparty/mainui_cpp/menus/AdvancedControls.cpp",[
 ('\tCMenuSlider\tsensitivity;\n','\tCMenuSlider\tsensitivity;\n\tCMenuSlider\tviewmodelFov;\n'),
 ('\tsensitivity.LinkCvar( "sensitivity" );\n','\tsensitivity.LinkCvar( "sensitivity" );\n\tviewmodelFov.LinkCvar( "viewmodel_fov" );\n'),
 ('\tsensitivity.WriteCvar();\n','\tsensitivity.WriteCvar();\n\tviewmodelFov.WriteCvar();\n'),
 ('\tsensitivity.SetCoord( 72, 690 );\n','\tsensitivity.SetCoord( 72, 690 );\n\n\tviewmodelFov.szName = L( "Viewmodel FOV" );\n\tviewmodelFov.Setup( 60.0f, 120.0f, 1.0f );\n\tviewmodelFov.SetCoord( 480, 260 );\n'),
 ('\tAddItem( sensitivity );\n','\tAddItem( sensitivity );\n\tAddItem( viewmodelFov );\n'),
])
PY
grep -c viewmodel_fov $C/cl_dll/hud.cpp $C/3rdparty/mainui_cpp/menus/AdvancedControls.cpp
grep -c ApplyViewModelFov $C/cl_dll/StudioModelRenderer.cpp

python3 overlay/touchedit.py
python3 overlay/myip.py

# 27. background throttle: when the app loses focus the engine keeps a running
# listen server at full speed (sleeptime 1). On Android that keeps the phone hot,
# so run at ~10 fps while in the background.
python3 - <<PY
p="xash3d-fwgs/engine/common/host.c"
s=open(p).read()
old="""\tcase HOST_NOFOCUS:
\t\tif( SV_Active() && CL_IsInGame())
\t\t\treturn host_sleeptime.value;
\t\t// fallthrough
"""
new="""\tcase HOST_NOFOCUS:
#if XASH_ANDROID
\t\treturn 100; // background: ~10 fps instead of full speed
#else
\t\tif( SV_Active() && CL_IsInGame())
\t\t\treturn host_sleeptime.value;
\t\t// fallthrough
#endif
"""
assert s.count(old)==1
open(p,"w").write(s.replace(old,new,1))
PY
grep -c "background: ~10 fps" xash3d-fwgs/engine/common/host.c

# 28. auto-pause: SDL_HINT_ANDROID_BLOCK_ON_PAUSE is 0 in this engine, so the game
# (server + bots) keeps running when you leave the app. Pause it when focus is lost
# and resume it when you come back (only if we paused it, never undoes your own pause).
python3 - <<'PY'
p="xash3d-fwgs/engine/platform/sdl2/host_sdl2.c"
s=open(p).read()

helper='''#if XASH_ANDROID
static qboolean csd_autopaused;

// leaving the app pauses a running game, coming back resumes it
static void CSD_AutoPause( qboolean away )
{
	if( away )
	{
		if( host.type == HOST_NORMAL && SV_Active() && CL_IsInGame() && !cl.paused )
		{
			Cbuf_AddText( "pausable 1\\npause\\n" );
			csd_autopaused = true;
		}
	}
	else if( csd_autopaused )
	{
		csd_autopaused = false;
		if( cl.paused )
			Cbuf_AddText( "pause\\n" );
	}
}
#endif

'''
k="static void SDLash_ActiveEvent( int gain )"
assert s.count(k)==1
s=s.replace(k,helper+k,1)

a="\t\t\t\tHost_WriteConfig();\n#endif\n\t\t\tbreak;"
assert s.count(a)==1
s=s.replace(a,"\t\t\t\tHost_WriteConfig();\n\t\t\tCSD_AutoPause( true );\n#endif\n\t\t\tbreak;",1)

g="\t\tcase SDL_WINDOWEVENT_FOCUS_GAINED:\n\t\t\tSDLash_ActiveEvent( true );\n\t\t\tbreak;"
assert s.count(g)==1
s=s.replace(g,"\t\tcase SDL_WINDOWEVENT_FOCUS_GAINED:\n\t\t\tSDLash_ActiveEvent( true );\n#if XASH_ANDROID\n\t\t\tCSD_AutoPause( false );\n#endif\n\t\t\tbreak;",1)
open(p,"w").write(s)
PY
grep -c "CSD_AutoPause" xash3d-fwgs/engine/platform/sdl2/host_sdl2.c

# 28b. menus drawn at 45 fps: while a menu is open (main, pause, options, team, class,
# buy) only the drawing is limited, the game, input and server keep running at full
# speed. cvar csd_menu_fps, 0 = off.
python3 - <<'PY'
p="xash3d-fwgs/engine/common/host.c"
s=open(p).read()
if "csd_menu_fps" not in s:
    a='CVAR_DEFINE( host_maxfps, "fps_max", "72", FCVAR_ARCHIVE|FCVAR_FILTERABLE, "host fps upper limit" );\n'
    assert a in s
    s=s.replace(a,a+'CVAR_DEFINE_AUTO( csd_menu_fps, "45", FCVAR_ARCHIVE, "frames drawn per second while a menu is open, 0 to disable" );\n',1)
    a="\tCvar_RegisterVariable( &host_maxfps );\n"
    assert s.count(a)==1
    s=s.replace(a,a+"\tCvar_RegisterVariable( &csd_menu_fps );\n",1)
    open(p,"w").write(s)
p="xash3d-fwgs/engine/client/cl_main.c"
s=open(p).read()
if "csd_menu_fps" not in s:
    a="\t// update the screen\n\tSCR_UpdateScreen ();\n"
    assert s.count(a)==1
    s=s.replace(a,"""\t// CS-Droid: with a menu open, draw at most csd_menu_fps frames per second;\n\t// everything else in this frame still runs at full rate\n\t{\n\t\textern convar_t csd_menu_fps;\n\t\tstatic double csd_next_draw;\n\t\tdouble csd_now = Sys_DoubleTime();\n\n\t\tif( cls.key_dest != key_menu || csd_menu_fps.value <= 0.0f )\n\t\t{\n\t\t\tcsd_next_draw = 0.0;\n\t\t\tSCR_UpdateScreen ();\n\t\t}\n\t\telse if( csd_now >= csd_next_draw )\n\t\t{\n\t\t\tcsd_next_draw += 1.0 / csd_menu_fps.value;\n\t\t\tif( csd_next_draw < csd_now )\n\t\t\t\tcsd_next_draw = csd_now;\n\t\t\tSCR_UpdateScreen ();\n\t\t}\n\t}\n""",1)
    open(p,"w").write(s)
PY
grep -c csd_menu_fps xash3d-fwgs/engine/common/host.c xash3d-fwgs/engine/client/cl_main.c

# 29. declared as a game + link-time optimisation.
# - android:isGame / appCategory=game lets Android's Game Mode manage the app
#   (power and performance profiles on newer phones).
# - engine libs are built with the engine's own --enable-lto option (the client libs
#   get -flto=thin in overlay/cs16lib/build.gradle.kts). Debug info is already stripped
#   from the packaged .so files (step 9). To turn LTO off, delete the second block here
#   and the -flto=thin flags in overlay/cs16lib/build.gradle.kts.
python3 - <<PY
p="$A/AndroidManifest.xml"
s=open(p).read()
if 'android:isGame' not in s:
    s=s.replace('<application','<application android:isGame="true"',1)
if 'android:appCategory' not in s:
    s=s.replace('<application','<application android:appCategory="game"',1)
open(p,'w').write(s)
PY
grep -c 'android:isGame' $A/AndroidManifest.xml
grep -c 'android:appCategory' $A/AndroidManifest.xml

python3 - <<PY
p="xash3d-fwgs/scripts/configure-ninja.py"
s=open(p).read()
a='"--skip-sdl2-sanity-check", "--enable-bundled-deps"]'
assert a in s
if '"--enable-lto"' not in s:
    s=s.replace(a,'"--skip-sdl2-sanity-check", "--enable-bundled-deps", "--enable-lto"]',1)
open(p,"w").write(s)
PY
grep -c 'enable-lto' xash3d-fwgs/scripts/configure-ninja.py

# 30. scoreboard speaker icon: a small green speaker is drawn left of a player's name
# while they are talking on voice chat (like GoldClient). HUD_VoiceStatus records
# who is talking; the scoreboard draws the icon with plain rectangles (no sprite needed).
python3 - <<PY
p="$C/cl_dll/hud/scoreboard.cpp"
s=open(p).read()
if "g_csd_talk_until" not in s:
    a="#define ROW_GAP  15\n"
    assert a in s
    s=s.replace(a,a+"""
// CS-Droid: who is talking on voice chat (set from HUD_VoiceStatus), as a HUD time
float g_csd_talk_until[MAX_PLAYERS + 2];

static void CSD_DrawSpeaker( int x, int y )
{
	y += 3;
	FillRGBA( x,      y + 3, 3, 4,  0, 255, 0, 255 );
	FillRGBA( x + 3,  y + 1, 2, 8,  0, 255, 0, 255 );
	FillRGBA( x + 7,  y + 3, 1, 4,  0, 255, 0, 200 );
	FillRGBA( x + 9,  y + 1, 1, 8,  0, 255, 0, 140 );
}
""",1)
    a="\t\tDrawUtils::DrawHudString( g_Columns[COL_NAME].start + nameoffset, ypos, g_Columns[COL_NAME].start + 350, pl_info->name, r, g, b );\n"
    assert s.count(a)==1
    s=s.replace(a,a+"""
		if( g_csd_talk_until[best_player] > gHUD.m_flTime )
			CSD_DrawSpeaker( xstart + 3, ypos );
""",1)
    a="void CHudScoreboard :: InitHUDData( void )\n{\n"
    assert a in s
    s=s.replace(a,a+"\tmemset( g_csd_talk_until, 0, sizeof( g_csd_talk_until ));\n",1)
    open(p,"w").write(s)

p="$C/cl_dll/cdll_int.cpp"
s=open(p).read()
if "g_csd_talk_until" not in s:
    a="void DLLEXPORT HUD_VoiceStatus(int entindex, qboolean bTalking)\n{\n"
    assert a in s
    s=s.replace(a,"extern float g_csd_talk_until[];\n\n"+a+"""	// CS-Droid: remember who talks for the scoreboard speaker icon (-1 = local player)
	{
		int csd_idx = entindex;
		cl_entity_t *csd_lp = gEngfuncs.GetLocalPlayer();
		if( csd_idx == -1 && csd_lp )
			csd_idx = csd_lp->index;
		if( csd_idx > 0 && csd_idx <= MAX_PLAYERS )
			g_csd_talk_until[csd_idx] = bTalking ? gHUD.m_flTime + 60.0f : 0.0f;
	}
""",1)
    open(p,"w").write(s)
PY
grep -c g_csd_talk_until $C/cl_dll/hud/scoreboard.cpp $C/cl_dll/cdll_int.cpp

# 31. UT announcer sounds (UTSounds plugin ported into the client, no AMX Mod X
# needed). Options > Advanced > "UT sounds" (cl_utsounds, off by default).
mkdir -p $A/assets/cstrike/sound/utsounds
cp overlay/utsounds/sound/*.wav $A/assets/cstrike/sound/utsounds/
cp overlay/utsounds/csd_utsounds.h $C/cl_dll/csd_utsounds.h
C="$C" python3 - <<'PY'
import os
C=os.environ["C"]
def edit(f,pairs):
    s=open(C+f).read()
    if "CSD_UT_" in s or "cl_utsounds" in s:
        return
    for a,b in pairs:
        assert s.count(a)==1,(f,a[:60])
        s=s.replace(a,b,1)
    open(C+f,"w").write(s)

edit("/cl_dll/death.cpp",[
 ('#include "strl.h"\n', '#include "strl.h"\n#include <stdlib.h>\n#include "csd_utsounds.h"\n'),
 ('cl_killsound_path = CVAR_CREATE( "cl_killsound_path", "buttons/bell1.wav", FCVAR_ARCHIVE );', 'cl_killsound_path = CVAR_CREATE( "cl_killsound_path", "buttons/bell1.wav", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "cl_utsounds", "0", FCVAR_ARCHIVE );'),
 ('memset( rgDeathNoticeList, 0, sizeof(rgDeathNoticeList) );', 'memset( rgDeathNoticeList, 0, sizeof(rgDeathNoticeList) );\n\tCSD_UT_Reset();'),
 ('\tint x, y, r, g, b, i;\n', '\tint x, y, r, g, b, i;\n\n\tCSD_UT_Draw( flTime );\n'),
 ('if( i == 0 )\n\t\tm_iFlags', 'if( i == 0 && !CSD_UT_Showing( flTime ))\n\t\tm_iFlags'),
 ('\t// Play kill sound\n', '\tCSD_UT_Death( killer, victim, headshot, killedwith + 2 );\n\n\t// Play kill sound\n'),
])
import re
f="/cl_dll/hud_msg.cpp"
s=open(C+f).read()
if "CSD_UT_Spawn" not in s:
    s,n=re.subn(r'(int CHud\s*::\s*MsgFunc_ResetHUD\s*\([^)]*\)\s*\{)',r'\1\n\textern void CSD_UT_Spawn( void );\n\tCSD_UT_Spawn();\n',s)
    assert n==1
    # the declaration must be at file scope for correct linkage
    s=s.replace('\n\textern void CSD_UT_Spawn( void );','')
    s=re.sub(r'(int CHud\s*::\s*MsgFunc_ResetHUD)',r'void CSD_UT_Spawn( void );\n\n\1',s,count=1)
    open(C+f,"w").write(s)

edit("/3rdparty/mainui_cpp/menus/AdvancedControls.cpp",[
 ('\tCMenuCheckBox\tcrosshair;\n','\tCMenuCheckBox\tcrosshair;\n\tCMenuCheckBox\tutSounds;\n'),
 ('\tcrosshair.WriteCvar();\n','\tcrosshair.WriteCvar();\n\tutSounds.WriteCvar();\n'),
 ('\tAddItem( crosshair );\n','\tutSounds.SetNameAndStatus( L( "UT sounds" ), L( "Unreal Tournament announcer: headshots, multikills, killing sprees" ));\n\tutSounds.LinkCvar( "cl_utsounds" );\n\tutSounds.SetCoord( 72, 210 );\n\n\tAddItem( utSounds );\n\tAddItem( crosshair );\n'),
])
PY
grep -c CSD_UT_ $C/cl_dll/death.cpp $C/cl_dll/hud_msg.cpp
grep -c cl_utsounds $C/3rdparty/mainui_cpp/menus/AdvancedControls.cpp
bash overlay/update.sh

# CS 1.6 in-game fonts, replacing the xash-extras ones copied earlier
cp overlay/gamefonts/*.fnt overlay/gamefonts/*.png $A/assets/

# CS 1.6 menu fonts: bundle Tahoma + Verdana Bold so the menu does not fall back to Fira Sans
mkdir -p $A/assets/gfx/fonts
cp overlay/fonts/tahoma.ttf overlay/fonts/verdanab.ttf $A/assets/gfx/fonts/

python3 overlay/steam_voice.py

python3 overlay/steam_stretch.py

# touch buttons in their own pass at the device's native resolution
# (needs the stretch step above and steam_stretch.py)

python3 overlay/steam_motd_spec.py


# run every line of a multi-line paste in the console
python3 overlay/console_multiline.py
python3 overlay/console_plus.py
python3 overlay/console_steam.py
python3 overlay/console_float.py

# class menu at custom resolutions, and default_fov
python3 overlay/model_preview.py

python3 overlay/no_xash_label.py
python3 overlay/no_xash_names.py
python3 overlay/touch_cs_sens.py
python3 overlay/sniper_zoom.py
python3 overlay/tap_zoom.py
python3 overlay/sniper_tap.py
python3 overlay/radar_circle.py
bash overlay/no_version.sh

# CS 1.6 defaults, FPS top-left, cfg labels
python3 overlay/cs16_defaults.py
python3 overlay/cs16_retail.py

# faster sound mixer
python3 overlay/mix_opt.py
python3 overlay/volumetric_smoke.py
bash overlay/decal_fix.sh
sed -i 's|CVAR_DEFINE_AUTO( r_decals, "4096"|CVAR_DEFINE_AUTO( r_decals, "512"|' xash3d-fwgs/engine/client/dll_int/ref_common.c
sed -i 's|if( touch.precision )|if( 0 ) // CS-Droid: precision look disabled|' xash3d-fwgs/engine/client/input/in_touch.c
bash overlay/m4a1_reload.sh
python3 overlay/lan_hint.py
bash overlay/bundle_assets.sh

# CS-Droid: bots default to Normal (the game library's own default is Easy)
f=cs16-client/3rdparty/ReGameDLL_CS/regamedll/dlls/bot/cs_bot_init.cpp
sed -i 's|\("bot_difficulty", *\)"0"|\1"1"|' "$f"
grep -q '"bot_difficulty", *"1"' "$f" || { echo "bot_difficulty default not found"; exit 1; }
