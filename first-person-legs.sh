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
# client renderer: with cl_legs only the lower body is drawn: collapse the head and both arms
# (any bone whose name contains head/arm/hand/finger, plus everything parented to one)
edit("cs16-client/cl_dll/GameStudioModelRenderer.cpp", [(
 "\tStudioSaveBones();\n\n\tm_pPlayerInfo->renderframe = m_nFrameCount;\n",
 "\tStudioSaveBones();\n\n"
 "\t// CS-Droid: CSD_HIDE_BONES - cl_legs shows the lower body only, no head and no arms\n"
 "\tif( m_bCsdLegs )\n"
 "\t{\n"
 "\t\tstatic bool csd_hide[MAXSTUDIOBONES];\n"
 "\t\tmstudiobone_t *hb = (mstudiobone_t *)((byte *)m_pStudioHeader + m_pStudioHeader->boneindex);\n"
 "\t\tfor( int b = 0; b < m_pStudioHeader->numbones && b < MAXSTUDIOBONES; b++ )\n"
 "\t\t{\n"
 "\t\t\tchar low[64];\n"
 "\t\t\tint k = 0;\n"
 "\t\t\tfor( ; hb[b].name[k] && k < 63; k++ )\n"
 "\t\t\t\tlow[k] = ( hb[b].name[k] >= 'A' && hb[b].name[k] <= 'Z' ) ? hb[b].name[k] + 32 : hb[b].name[k];\n"
 "\t\t\tlow[k] = 0;\n"
 "\t\t\tcsd_hide[b] = strstr( low, \"head\" ) || strstr( low, \"arm\" ) || strstr( low, \"hand\" ) || strstr( low, \"finger\" )\n"
 "\t\t\t\t|| ( hb[b].parent >= 0 && csd_hide[hb[b].parent] );\n"
 "\t\t\tif( csd_hide[b] )\n"
 "\t\t\t{\n"
 "\t\t\t\tfor( int r = 0; r < 3; r++ )\n"
 "\t\t\t\t\tfor( int c = 0; c < 3; c++ )\n"
 "\t\t\t\t\t\t(*m_pbonetransform)[b][r][c] = 0.0f;\n"
 "\t\t\t}\n"
 "\t\t}\n"
 "\t}\n\n"
 "\tm_pPlayerInfo->renderframe = m_nFrameCount;\n")], "CSD_HIDE_BONES")
PY
