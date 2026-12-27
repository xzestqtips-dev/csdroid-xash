# _dpad button = the joystick (round dark pad with a moving thumb), but it presses W A S D:
# the thumb follows the finger, the movement snaps to one of 8 directions at full speed
# (W, W+D, D, S+D, S, S+A, A, W+A) with a small dead zone in the middle.
# - the dpad button is drawn with the joystick picture instead of the arrow cross
# - the thumb picture (gfx/touch/stick_thumb) was not shipped with the app at all, so the thumb
#   never showed: overlay/stick_thumb.png is added to extras.pk3
# Skipped with a WARN line, not a build failure, if an anchor is missing.
import os
import zipfile

ENGINE = "xash3d-fwgs/engine/client/input/in_touch.c"
PK3 = "xash3d-fwgs/android/app/src/main/assets/valve/extras.pk3"
THUMB = "overlay/stick_thumb.png"
THUMB_NAME = "gfx/touch/stick_thumb.png"  # the engine loads "gfx/touch/stick_thumb" (touch_stick_texture)

DIGITAL = r'''/* CS-Droid: a _dpad stick gives W A S D. The thumb stays analog (it follows the finger), the movement
   is snapped to the nearest of 8 directions at full strength, with a dead zone in the middle. Each
   direction owns a 45 degree sector, so pushing "up" with a bit of sideways drift stays plain W. */
static void Touch_DpadDigital( const touch_button_t *button, float *side, float *forward )
{
	static const float dir_side[8] = { 0.0f, 1.0f, 1.0f, 1.0f, 0.0f, -1.0f, -1.0f, -1.0f };
	static const float dir_fwd[8] = { 1.0f, 1.0f, 0.0f, -1.0f, -1.0f, -1.0f, 0.0f, 1.0f };
	float dead = 0.30f / Q_max( touch_dpad_radius.value, 0.25f );
	int sector;

	if( button->type != touch_dpad )
		return;

	if( sqrtf( *side * *side + *forward * *forward ) < dead )
	{
		*side = *forward = 0.0f;
		return;
	}

	// 0 = forward, counted clockwise (towards the right) in steps of 45 degrees
	sector = (int)floorf( atan2f( *side, *forward ) / 0.78539816f + 0.5f );
	sector = (( sector % 8 ) + 8 ) % 8;

	*side = dir_side[sector];
	*forward = dir_fwd[sector];
}
'''


def engine():
    try:
        s = open(ENGINE, errors="surrogateescape").read()
    except OSError:
        print("WARN dpad-stick: no in_touch.c")
        return

    if "TOUCH_IS_STICK" in s:
        return

    pairs = [
     ("static void Touch_ReleaseStick( touch_button_t *button )\n{\n\tif( !FBitSet( button->flags, TOUCH_FL_STICK ) || button->type != touch_joy )\n\t\treturn;\n\tif( button->type == touch_joy && button->finger == touch.move_finger )\n",
      "/* CS-Droid: a _dpad is always a stick; a _joy is one when its stick flag is set */\n"
      "#define TOUCH_IS_STICK( b ) (( FBitSet(( b )->flags, TOUCH_FL_STICK ) && ( b )->type == touch_joy ) || ( b )->type == touch_dpad )\n\n"
      "static void Touch_ReleaseStick( touch_button_t *button )\n{\n\tif( !TOUCH_IS_STICK( button ))\n\t\treturn;\n\tif( button->finger == touch.move_finger )\n"),
     ("\t*forward = -sy / length * amount;\n}\n",
      "\t*forward = -sy / length * amount;\n}\n\n" + DIGITAL),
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
     # the dpad button is drawn with the joystick picture (dark round pad) instead of the arrow cross;
     # a custom picture that is not the stock dpad one is left alone
     ("\t\t\t\t\tb->gl_texturenum = ref.dllFuncs.GL_LoadTexture( b->texture, NULL, 0, TF_IMAGE );\n",
      "\t\t\t\t\tb->gl_texturenum = ref.dllFuncs.GL_LoadTexture(( b->type == touch_dpad && Q_stristr( b->texture, \"dpad\" )) ? \"touch/gfx/joy\" : b->texture, NULL, 0, TF_IMAGE );\n"),
    ]
    for a, b in pairs:
        if s.count(a) != 1:
            print("WARN dpad-stick: skipped (anchor not found: %s)" % a[:60].strip().replace("\n", " "))
            return
    for a, b in pairs:
        s = s.replace(a, b)
    open(ENGINE, "w", errors="surrogateescape").write(s)
    print("ok dpad-stick")


def thumb():
    # the thumb picture lives in the app's extras.pk3 (patch.sh already packed the loose files into it)
    if not os.path.isfile(THUMB):
        print("WARN dpad-stick: %s missing, thumb not added" % THUMB)
        return
    if not os.path.isfile(PK3):
        print("WARN dpad-stick: no extras.pk3, thumb not added")
        return
    with zipfile.ZipFile(PK3) as z:
        if THUMB_NAME in z.namelist():
            return
    zi = zipfile.ZipInfo(THUMB_NAME, (2020, 1, 1, 0, 0, 0))
    zi.compress_type = zipfile.ZIP_DEFLATED
    zi.external_attr = 0o644 << 16
    with zipfile.ZipFile(PK3, "a") as z:
        z.writestr(zi, open(THUMB, "rb").read(), compresslevel=9)
    print("ok dpad-stick thumb texture")


engine()
thumb()
