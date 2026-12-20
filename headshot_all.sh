set -e
MP3="${1:?usage: bash headshot_all.sh /path/to/headshot.mp3}"
cp "$MP3" overlay/headshot.mp3
cat >> patch.sh <<'PS'
# 20. headshot sound as an in-game setting (Options > Advanced): cl_headshotsound
# plays misc/headshot.wav when you get a headshot kill (never on other players' kills)
mkdir -p $A/assets/cstrike/sound/misc
ffmpeg -y -loglevel error -i overlay/headshot.mp3 -ac 1 -ar 22050 -c:a pcm_s16le $A/assets/cstrike/sound/misc/headshot.wav
C="$C" python3 - <<'PY'
import os
C=os.environ["C"]
def edit(p,pairs):
    s=open(p).read()
    for a,b in pairs:
        assert a in s,(p,a[:50])
        s=s.replace(a,b,1)
    open(p,"w").write(s)
edit(C+"/cl_dll/death.cpp",[
 ('\tcl_killsound_path = CVAR_CREATE( "cl_killsound_path", "buttons/bell1.wav", FCVAR_ARCHIVE );',
  '\tcl_killsound_path = CVAR_CREATE( "cl_killsound_path", "buttons/bell1.wav", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "cl_headshotsound", "1", FCVAR_ARCHIVE );'),
 ('\tif ((killer_this_player || g_iUser2 == killer) &&\n\t\t!rgDeathNoticeList[i].bNonPlayerKill &&\n\t\t!rgDeathNoticeList[i].bSuicide &&\n\t\tcl_killsound->value > 0.0f)\n\t{',
  '\tif (killer_this_player &&\n\t\t!rgDeathNoticeList[i].bNonPlayerKill &&\n\t\t!rgDeathNoticeList[i].bSuicide &&\n\t\theadshot && CVAR_GET_FLOAT( "cl_headshotsound" ) > 0.0f)\n\t{\n\t\tPlaySound( "misc/headshot.wav", 1.0f );\n\t}\n\telse if ((killer_this_player || g_iUser2 == killer) &&\n\t\t!rgDeathNoticeList[i].bNonPlayerKill &&\n\t\t!rgDeathNoticeList[i].bSuicide &&\n\t\tcl_killsound->value > 0.0f)\n\t{'),
])
edit(C+"/3rdparty/mainui_cpp/menus/AdvancedControls.cpp",[
 ('\tCMenuCheckBox\tcrosshair;\n','\tCMenuCheckBox\tcrosshair;\n\tCMenuCheckBox\theadshotSnd;\n'),
 ('\tcrosshair.WriteCvar();\n','\tcrosshair.WriteCvar();\n\theadshotSnd.WriteCvar();\n'),
 ('\tinputDev.SetCoord( 72, 210 );\n','\tinputDev.SetCoord( 72, 210 );\n\n\theadshotSnd.SetNameAndStatus( L( "Headshot sound" ), L( "Play a sound when you get a headshot kill" ));\n\theadshotSnd.LinkCvar( "cl_headshotsound" );\n\theadshotSnd.SetCoord( 72, 210 );\n'),
 ('\tAddItem( crosshair );\n','\tAddItem( headshotSnd );\n\tAddItem( crosshair );\n'),
])
PY
grep -c cl_headshotsound $C/cl_dll/death.cpp $C/3rdparty/mainui_cpp/menus/AdvancedControls.cpp
PS
python3 - <<'PY'
p=".github/workflows/build.yml"
s=open(p).read()
a="      - name: Patch\n"
assert a in s and "install -y ffmpeg" not in s
s=s.replace(a,"      - name: ffmpeg\n        run: sudo apt-get install -y ffmpeg >/dev/null\n"+a,1)
open(p,"w").write(s)
PY
git add -A && git commit -qm "headshot sound setting" && git push
