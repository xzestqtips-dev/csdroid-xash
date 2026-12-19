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
APP_NAME="CS-Droid"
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
# SDL normalizes touch coords as event.getX() / mWidth, where mWidth is the
# *buffer* size from surfaceChanged (e.g. 960x720), but getX() is in *view*
# pixels (the stretched screen size). Result: taps land in the wrong place.
# Rescale every MotionEvent from view pixels to buffer pixels before SDL sees it.
python3 - <<PY
p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
if "csdFixTouch" not in s:
    a="mSurface.post(() -> csdStretch());"
    assert a in s
    s=s.replace(a,a+"\n\t\t\tcsdFixTouch();",1)
    m="""\t// CS-Droid: map touches from view pixels (stretched) to the fixed buffer size SDL normalizes by
\tprivate void csdFixTouch() {
\t\tmSurface.setOnTouchListener((v, e) -> {
\t\t\tint vw = v.getWidth(), vh = v.getHeight();
\t\t\tandroid.graphics.Rect f = mSurface.getHolder().getSurfaceFrame();
\t\t\tif (vw <= 0 || vh <= 0 || f.width() <= 0 || f.height() <= 0 || (f.width() == vw && f.height() == vh))
\t\t\t\treturn mSurface.onTouch(v, e);
\t\t\tandroid.graphics.Matrix mx = new android.graphics.Matrix();
\t\t\tmx.setScale(f.width() / (float) vw, f.height() / (float) vh);
\t\t\tandroid.view.MotionEvent c = android.view.MotionEvent.obtain(e);
\t\t\tc.transform(mx);
\t\t\tboolean r = mSurface.onTouch(v, c);
\t\t\tc.recycle();
\t\t\treturn r;
\t\t});
\t}

"""
    k="\t// JNI reads a snapshot"
    assert k in s
    s=s.replace(k,m+k,1)
    open(p,"w").write(s)
PY
grep -c csdFixTouch $E/app/src/main/java/su/xash/engine/XashActivity.java
