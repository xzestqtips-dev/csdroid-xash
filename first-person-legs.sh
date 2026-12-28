#!/bin/bash
# First-person legs (separate patch). Run from the directory holding xash3d-fwgs/ and cs16-client/,
# after patch.sh. Settings:
#   cl_legs 0/1         show your own body in first person (default 0)
#   cl_legs_back  10    how far behind the camera the body sits (units); raise it if the chest clips
#   cl_legs_up    0     move the body up/down (units); negative = lower
# When on, your own body is always part of the first-person scene, like CS2: look down and you see
# your torso and legs, animated with your movement. There is no pop-in at a pitch threshold.
# - the body stays upright (no aim-pitch lean), so the chest never swings in front of the camera
# - it sits a fixed distance behind the camera (a bit more while crouching), so the camera is never inside it
# - only hips, legs and feet are drawn; every other bone is folded into the hip joint
# - the third-person weapon model is hidden so it doesn't double up with your viewmodel
# - only used in a true first-person view: not while spectating, in third person, on a camera or
#   intermission view, or when the view entity is not the local player (the body is then drawn normally)
python3 - <<'PY'
import re


def tabs(s):
    # write code with 4-space indents; the sources use tabs
    return re.sub(r'^( {4})+', lambda m: '\t' * (len(m.group(0)) // 4), s, flags=re.M)


def edit(p, pairs, tag):
    s = open(p).read()
    if tag in s:
        return
    pairs = [(tabs(a), tabs(b)) for a, b in pairs]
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
"""            draw_player = false;
        }
    }

    // check for adding this entity""",
"""            draw_player = false;

            // CS-Droid: cl_legs - show our own body
            if( cl.local.health > 0 && Cvar_VariableValue( "cl_legs" ) > 0.0f )
                draw_player = true;
        }
    }

    // check for adding this entity""")], "cl_legs - show our own body")

# client: the cvars
edit("cs16-client/cl_dll/hud.cpp", [(
"""    CVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );""",
"""    CVAR_CREATE( "viewmodel_fov", "90", FCVAR_ARCHIVE );
    CVAR_CREATE( "cl_legs", "0", FCVAR_ARCHIVE ); // CS-Droid: first-person legs
    CVAR_CREATE( "cl_legs_back", "10", FCVAR_ARCHIVE );
    CVAR_CREATE( "cl_legs_up", "0", FCVAR_ARCHIVE );""")], 'CVAR_CREATE( "cl_legs", "0"')

# client view: is the camera really the local player's own eyes (not a camera entity, the
# intermission or a spectator view)? The body is only altered in that case.
edit("cs16-client/cl_dll/view.cpp", [(
"""void DLLEXPORT V_CalcRefdef( struct ref_params_s *pparams )
{
""",
"""// CS-Droid: cl_legs - true first-person view of the local player
int g_csdViewIsLocal = 0;

void DLLEXPORT V_CalcRefdef( struct ref_params_s *pparams )
{
    g_csdViewIsLocal = ( pparams->viewentity == pparams->playernum + 1 && !pparams->intermission
        && !pparams->spectator && pparams->health > 0 ) ? 1 : 0;

""")], "g_csdViewIsLocal = ( ")

# client renderer: flag + shift the model back + hide the third-person weapon
edit("cs16-client/cl_dll/GameStudioModelRenderer.h", [(
"    bool m_bLocal;\n", "    bool m_bLocal;\n    bool m_bCsdLegs; // CS-Droid: drawing our own body in first person\n")], "m_bCsdLegs; // CS-Droid")

edit("cs16-client/cl_dll/GameStudioModelRenderer.cpp", [
("    iret = _StudioDrawPlayer(flags, pplayer);\n",
"""    // CS-Droid: cl_legs - own body in first person: move it back so the camera is not inside it
    m_bCsdLegs = false;
    vec3_t csd_saved_origin = { 0, 0, 0 };
    float csd_saved_pitch = 0.0f;
    {
        static cvar_t *legs, *legs_back, *legs_up;
        extern int g_csdViewIsLocal;
        cl_entity_t *cur = IEngineStudio.GetCurrentEntity();

        // looked up again until found, so a late-created cvar is never missed for the whole session
        if( !legs ) legs = gEngfuncs.pfnGetCvarPointer( "cl_legs" );
        if( !legs_back ) legs_back = gEngfuncs.pfnGetCvarPointer( "cl_legs_back" );
        if( !legs_up ) legs_up = gEngfuncs.pfnGetCvarPointer( "cl_legs_up" );

        if( legs && legs->value > 0.0f && cur && cur == gEngfuncs.GetLocalPlayer() && g_csdViewIsLocal
            && !CL_IsThirdPerson() && !g_iUser1 )
        {
            vec3_t va;
            gEngfuncs.GetViewAngles( va );
            float yaw = va[YAW] * ( M_PI / 180.0f );
            float back = legs_back ? legs_back->value : 10.0f;

            if( cur->curstate.usehull == 1 ) // crouching: the torso leans forward in the crouch poses
                back += 4.0f;

            m_bCsdLegs = true;
            VectorCopy( cur->origin, csd_saved_origin );
            csd_saved_pitch = cur->angles[PITCH];
            cur->origin[0] -= cos( yaw ) * back;
            cur->origin[1] -= sin( yaw ) * back;
            if( legs_up )
                cur->origin[2] += legs_up->value;
            cur->angles[PITCH] = 0.0f; // upright body, no aim lean
        }
    }

    iret = _StudioDrawPlayer(flags, pplayer);

    if( m_bCsdLegs )
    {
        VectorCopy( csd_saved_origin, IEngineStudio.GetCurrentEntity()->origin );
        IEngineStudio.GetCurrentEntity()->angles[PITCH] = csd_saved_pitch;
        m_bCsdLegs = false;
    }
"""),
("        m_pPlayerInfo = NULL;\n\n        if (pplayer->weaponmodel)\n        {\n            studiohdr_t *saveheader = m_pStudioHeader;\n",
 "        m_pPlayerInfo = NULL;\n\n        if (pplayer->weaponmodel && !m_bCsdLegs)\n        {\n            studiohdr_t *saveheader = m_pStudioHeader;\n"),
], "m_bCsdLegs = false;")

# client renderer: with cl_legs only the lower body is drawn (hips, legs, feet)
edit("cs16-client/cl_dll/GameStudioModelRenderer.cpp", [(
"    StudioSaveBones();\n\n    m_pPlayerInfo->renderframe = m_nFrameCount;\n",
"""    StudioSaveBones();

    // CS-Droid: CSD_HIDE_BONES - cl_legs keeps only the hips, legs and feet, like CS2. Everything
    // else is folded into the hip joint, so it doesn't matter how a model names its head or arms.
    if( m_bCsdLegs )
    {
        bool csd_leg[MAXSTUDIOBONES], csd_keep[MAXSTUDIOBONES];
        mstudiobone_t *hb = (mstudiobone_t *)((byte *)m_pStudioHeader + m_pStudioHeader->boneindex);
        int count = m_pStudioHeader->numbones < MAXSTUDIOBONES ? m_pStudioHeader->numbones : MAXSTUDIOBONES;
        int hip = -1;

        for( int b = 0; b < count; b++ )
        {
            char low[64];
            int k = 0;
            for( ; hb[b].name[k] && k < 63; k++ )
                low[k] = ( hb[b].name[k] >= 'A' && hb[b].name[k] <= 'Z' ) ? hb[b].name[k] + 32 : hb[b].name[k];
            low[k] = 0;
            csd_leg[b] = strstr( low, "leg" ) || strstr( low, "thigh" ) || strstr( low, "calf" ) || strstr( low, "foot" ) || strstr( low, "toe" )
                || ( hb[b].parent >= 0 && csd_leg[hb[b].parent] );
            csd_keep[b] = csd_leg[b];
            if( hip < 0 && strstr( low, "pelvis" ))
                hip = b;
        }

        // the joints the legs hang from stay too
        for( int b = 0; b < count; b++ )
        {
            if( !csd_leg[b] )
                continue;
            if( hip < 0 )
                hip = hb[b].parent;
            for( int up = hb[b].parent; up >= 0; up = hb[up].parent )
                csd_keep[up] = true;
        }
        if( hip >= 0 )
            csd_keep[hip] = true;

        float at[3] = { 0.0f, 0.0f, 0.0f };
        for( int r = 0; r < 3; r++ )
            at[r] = hip >= 0 ? (*m_pbonetransform)[hip][r][3] : m_pCurrentEntity->origin[r];

        for( int b = 0; b < count; b++ )
        {
            if( csd_keep[b] )
                continue;
            for( int r = 0; r < 3; r++ )
            {
                for( int c = 0; c < 3; c++ )
                    (*m_pbonetransform)[b][r][c] = 0.0f;
                (*m_pbonetransform)[b][r][3] = at[r];
            }
        }
    }

    m_pPlayerInfo->renderframe = m_nFrameCount;
""")], "CSD_HIDE_BONES")
PY
