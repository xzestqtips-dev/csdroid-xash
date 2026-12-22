# CS 1.6 style aiming for touch:
#  - touch_sensitivity: one overall multiplier, like "sensitivity" (1 = current feel)
#  - touch_zoom_sens 1: while zoomed (scope, AUG, SG) a swipe turns less, scaled by
#    fov / default_fov * zoom_sensitivity_ratio, exactly like the mouse in CS 1.6
p = "xash3d-fwgs/engine/client/input/in_touch.c"
s = open(p).read()

def rep(a, b):
    global s
    assert s.count(a) == 1, a
    s = s.replace(a, b, 1)

if "touch_zoom_sens" not in s:
    rep('static CVAR_DEFINE_AUTO( touch_yaw, "120", FCVAR_FILTERABLE, "touch yaw sensitivity" );\n',
        'static CVAR_DEFINE_AUTO( touch_yaw, "120", FCVAR_FILTERABLE, "touch yaw sensitivity" );\n'
        'static CVAR_DEFINE_AUTO( touch_sensitivity, "1", FCVAR_ARCHIVE, "overall touch look multiplier (like sensitivity)" );\n'
        'static CVAR_DEFINE_AUTO( touch_zoom_sens, "1", FCVAR_ARCHIVE, "scale touch look by zoom like CS 1.6 (fov / default_fov * zoom_sensitivity_ratio)" );\n'
        'static CVAR_DEFINE_AUTO( touch_zoom_min, "0.6", FCVAR_ARCHIVE, "lowest zoom scale for touch look (raise for faster scoped aim)" );\n')
    rep('\tCvar_RegisterVariable( &touch_yaw );\n',
        '\tCvar_RegisterVariable( &touch_yaw );\n'
        '\tCvar_RegisterVariable( &touch_sensitivity );\n'
        '\tCvar_RegisterVariable( &touch_zoom_sens );\n'
        '\tCvar_RegisterVariable( &touch_zoom_min );\n')
    rep('\t\t// accumulate\n\t\ttouch.yaw -= dx * touch_yaw.value;\n\t\ttouch.pitch += dy * touch_pitch.value;\n',
        '\t\t// CS-Droid: CS 1.6 style sensitivity\n'
        '\t\tfloat sens = touch_sensitivity.value > 0.0f ? touch_sensitivity.value : 1.0f;\n'
        '\n'
        '\t\tif( touch_zoom_sens.value != 0.0f )\n'
        '\t\t{\n'
        '\t\t\tconvar_t *dfov = Cvar_FindVar( "default_fov" );\n'
        '\t\t\tconvar_t *zratio = Cvar_FindVar( "zoom_sensitivity_ratio" );\n'
        '\t\t\tfloat def = ( dfov && dfov->value > 1.0f ) ? dfov->value : 90.0f;\n'
        '\t\t\tfloat fov = cl.local.scr_fov;\n'
        '\n'
        '\t\t\tif( fov > 1.0f && fov < def - 0.5f )\n'
        '\t\t\t{\n'
        '\t\t\t\tfloat k = ( fov / def ) * (( zratio && zratio->value > 0.0f ) ? zratio->value : 1.0f );\n'
        '\t\t\t\tif( k < touch_zoom_min.value ) k = touch_zoom_min.value; // CS-Droid: keep high zoom usable\n'
        '\t\t\t\tsens *= k;\n'
        '\t\t\t}\n'
        '\t\t}\n'
        '\n'
        '\t\t// accumulate\n'
        '\t\ttouch.yaw -= dx * touch_yaw.value * sens;\n'
        '\t\ttouch.pitch += dy * touch_pitch.value * sens;\n')
    open(p, "w").write(s)
print("touch cs sens ok")
