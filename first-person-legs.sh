#!/bin/bash
# First-person legs (separate patch). Run from the directory holding xash3d-fwgs/ and cs16-client/,
# after patch.sh. New setting:  cl_legs 0/1  (default 0)
# When on, looking down (more than ~20 degrees) shows your own body, like CS2. The model is moved a
# little backwards so the camera is not inside the chest, and the third-person weapon model is
# hidden so it doesn't double up with your viewmodel.
python3 - <<'PY'
def edit(p, pairs, tag):
    s = open(p).read()
    if tag in s:
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print("WARN first-person-legs: skipped %s (anchor not found in %s)" % (tag, p))
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(p, "w").write(s)
    print("ok", tag)

# engine: let the local player entity through the first-person filter when cl_legs is on
edit("xash3d-fwgs/engine/client/cl_frame.c", [(
 "\t\t\tdraw_player = false;\n\t\t}\n\t}\n\n\t// check for adding this entity",
 "\t\t\tdraw_player = false;\n\n"
 "\t\t\t// CS-Droid: cl_legs - show our own body when looking down\n"
 "\t\t\tif( cl.local.health > 0 && cl.viewangles[PITCH] > 20.0f && Cvar_VariableValue( \"cl_legs\" ) > 0.0f )\n"
 "\t\t\t\tdraw_player = true;\n"
 "\t\t}\n\t}\n\n\t// check for adding this entity")], "cl_legs - show our own body")

# client: the cvar
edit("cs16-client/cl_dll/hud.cpp", [(
 '\tCVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );',
 '\tCVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );\n\tCVAR_CREATE( "cl_legs", "0", FCVAR_ARCHIVE ); // CS-Droid: first-person legs')], "cl_legs\", \"0\"")

# client renderer: flag + shift the model back + hide the third-person weapon
edit("cs16-client/cl_dll/GameStudioModelRenderer.h", [(
 "\tbool m_bLocal;\n", "\tbool m_bLocal;\n\tbool m_bCsdLegs; // CS-Droid: drawing our own body in first person\n")], "m_bCsdLegs; // CS-Droid")

edit("cs16-client/cl_dll/GameStudioModelRenderer.cpp", [
 ("\tiret = _StudioDrawPlayer(flags, pplayer);\n",
  "\t// CS-Droid: cl_legs - own body in first person: move it back so the camera is not inside it\n"
  "\tm_bCsdLegs = false;\n"
  "\tvec3_t csd_saved_origin = { 0, 0, 0 };\n"
  "\t{\n"
  "\t\tstatic cvar_t *legs = gEngfuncs.pfnGetCvarPointer( \"cl_legs\" );\n"
  "\t\tcl_entity_t *cur = IEngineStudio.GetCurrentEntity();\n"
  "\t\tif( legs && legs->value > 0.0f && cur && cur == gEngfuncs.GetLocalPlayer() && !CL_IsThirdPerson() )\n"
  "\t\t{\n"
  "\t\t\tvec3_t va;\n"
  "\t\t\tgEngfuncs.GetViewAngles( va );\n"
  "\t\t\tif( va[PITCH] > 20.0f )\n"
  "\t\t\t{\n"
  "\t\t\t\tfloat back = 8.0f * min( va[PITCH] / 90.0f, 1.0f );\n"
  "\t\t\t\tfloat yaw = va[YAW] * ( M_PI / 180.0f );\n"
  "\t\t\t\tm_bCsdLegs = true;\n"
  "\t\t\t\tVectorCopy( cur->origin, csd_saved_origin );\n"
  "\t\t\t\tcur->origin[0] -= cos( yaw ) * back;\n"
  "\t\t\t\tcur->origin[1] -= sin( yaw ) * back;\n"
  "\t\t\t}\n"
  "\t\t}\n"
  "\t}\n\n"
  "\tiret = _StudioDrawPlayer(flags, pplayer);\n\n"
  "\tif( m_bCsdLegs )\n"
  "\t{\n"
  "\t\tVectorCopy( csd_saved_origin, IEngineStudio.GetCurrentEntity()->origin );\n"
  "\t\tm_bCsdLegs = false;\n"
  "\t}\n"),
 ("\t\tm_pPlayerInfo = NULL;\n\n\t\tif (pplayer->weaponmodel)\n\t\t{\n\t\t\tstudiohdr_t *saveheader = m_pStudioHeader;\n",
  "\t\tm_pPlayerInfo = NULL;\n\n\t\tif (pplayer->weaponmodel && !m_bCsdLegs)\n\t\t{\n\t\t\tstudiohdr_t *saveheader = m_pStudioHeader;\n"),
 ], "m_bCsdLegs = false;")
PY
