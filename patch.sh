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

# 7. stretch + center the game surface
python3 - <<PY
p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
old="mSurface.getHolder().setFixedSize(fw, fh);"
new="""mSurface.getHolder().setFixedSize(fw, fh);
\t\t\tandroid.view.ViewGroup.LayoutParams slp = mSurface.getLayoutParams();
\t\t\tif (slp != null) {
\t\t\t\tslp.width = android.view.ViewGroup.LayoutParams.MATCH_PARENT;
\t\t\t\tslp.height = android.view.ViewGroup.LayoutParams.MATCH_PARENT;
\t\t\t\tmSurface.setLayoutParams(slp);
\t\t\t}"""
assert old in s
open(p,"w").write(s.replace(old,new,1))
PY
grep -c MATCH_PARENT $E/app/src/main/java/su/xash/engine/XashActivity.java
# 7. stretch the game surface to fill the screen
python3 - <<PY
p="$E/app/src/main/java/su/xash/engine/XashActivity.java"
s=open(p).read()
old="if (fw > 0 && fh > 0 && mSurface != null) mSurface.getHolder().setFixedSize(fw, fh);"
new="""if (fw > 0 && fh > 0 && mSurface != null) {
\t\t\tmSurface.getHolder().setFixedSize(fw, fh);
\t\t\tandroid.view.ViewGroup.LayoutParams slp = mSurface.getLayoutParams();
\t\t\tif (slp != null) {
\t\t\t\tslp.width = android.view.ViewGroup.LayoutParams.MATCH_PARENT;
\t\t\t\tslp.height = android.view.ViewGroup.LayoutParams.MATCH_PARENT;
\t\t\t\tmSurface.setLayoutParams(slp);
\t\t\t}
\t\t}"""
assert old in s
open(p,"w").write(s.replace(old,new,1))
PY
grep -c MATCH_PARENT $E/app/src/main/java/su/xash/engine/XashActivity.java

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
