# _dpad button = the joystick (round pad with a moving thumb), but it presses W A S D:
# every axis is fully on or off, so you get 8 directions at full speed instead of analog speed.
# Skipped with a WARN line, not a build failure, if an anchor is missing.
p = "xash3d-fwgs/engine/client/input/in_touch.c"
try:
    s = open(p, errors="surrogateescape").read()
except OSError:
    print("WARN dpad-stick: no in_touch.c")
    raise SystemExit

if "TOUCH_IS_STICK" in s:
    raise SystemExit

pairs = [
 ("static void Touch_ReleaseStick( touch_button_t *button )\n{\n\tif( !FBitSet( button->flags, TOUCH_FL_STICK ) || button->type != touch_joy )\n\t\treturn;\n\tif( button->type == touch_joy && button->finger == touch.move_finger )\n",
  "/* CS-Droid: a _dpad is always a stick; a _joy is one when its stick flag is set */\n"
  "#define TOUCH_IS_STICK( b ) (( FBitSet(( b )->flags, TOUCH_FL_STICK ) && ( b )->type == touch_joy ) || ( b )->type == touch_dpad )\n\n"
  "static void Touch_ReleaseStick( touch_button_t *button )\n{\n\tif( !TOUCH_IS_STICK( button ))\n\t\treturn;\n\tif( button->finger == touch.move_finger )\n"),
 ("\t*forward = -sy / length * amount;\n}\n",
  "\t*forward = -sy / length * amount;\n}\n\n"
  "/* CS-Droid: a _dpad stick gives W A S D - each axis is fully on or off (8 directions) */\n"
  "static void Touch_DpadDigital( const touch_button_t *button, float *side, float *forward )\n{\n"
  "\tif( button->type != touch_dpad )\n\t\treturn;\n\n"
  "\t*side = *side > 0.38f ? 1.0f : ( *side < -0.38f ? -1.0f : 0.0f );\n"
  "\t*forward = *forward > 0.38f ? 1.0f : ( *forward < -0.38f ? -1.0f : 0.0f );\n}\n"),
 ("if( FBitSet( b->flags, TOUCH_FL_STICK ) && b->type == touch_joy)\n",
  "if( TOUCH_IS_STICK( b ))\n"),
 ("\t\tTouch_StickVector( touch.move_button, x, y, &touch.side, &touch.forward );\n\t\treturn;\n",
  "\t\tTouch_StickVector( touch.move_button, x, y, &touch.side, &touch.forward );\n\t\tTouch_DpadDigital( touch.move_button, &touch.side, &touch.forward );\n\t\treturn;\n"),
 ("\t\t\tif( FBitSet( button->flags, TOUCH_FL_STICK ) && button->type == touch_joy)\n\t\t\t{\n\t\t\t\tfloat rx",
  "\t\t\tif( TOUCH_IS_STICK( button ))\n\t\t\t{\n\t\t\t\tfloat rx"),
 ("\t\t\tif( FBitSet( button->flags, TOUCH_FL_STICK ) && button->type == touch_joy && button->finger != -1 )\n",
  "\t\t\tif( TOUCH_IS_STICK( button ) && button->finger != -1 )\n"),
 ("\t\t\t\ttouch.move_stick = FBitSet( button->flags, TOUCH_FL_STICK ) && button->type == touch_joy;\n",
  "\t\t\t\ttouch.move_stick = TOUCH_IS_STICK( button );\n"),
 ("\t\t\t\tif( touch.move_stick )\n\t\t\t\t\tTouch_StickVector( button, x, y, &touch.side, &touch.forward );\n",
  "\t\t\t\tif( touch.move_stick )\n\t\t\t\t{\n\t\t\t\t\tTouch_StickVector( button, x, y, &touch.side, &touch.forward );\n\t\t\t\t\tTouch_DpadDigital( button, &touch.side, &touch.forward );\n\t\t\t\t}\n"),
]
for a, b in pairs:
    if s.count(a) != 1:
        print("WARN dpad-stick: skipped (anchor not found: %s)" % a[:60].strip().replace("\n", " "))
        raise SystemExit
for a, b in pairs:
    s = s.replace(a, b)
open(p, "w", errors="surrogateescape").write(s)
print("ok dpad-stick")
