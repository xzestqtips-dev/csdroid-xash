#!/usr/bin/env bash
# fix for step 30: g_csd_talk_until is used above the line that defines it
set -euo pipefail
python3 - <<'PY'
p="cs16-client/cl_dll/hud/scoreboard.cpp"
s=open(p).read()
d="extern float g_csd_talk_until[MAX_PLAYERS + 2];"
a="void CHudScoreboard :: InitHUDData( void )"
if d not in s:
    assert s.count(a)==1
    open(p,"w").write(s.replace(a,d+"\n\n"+a,1))
PY
grep -c "extern float g_csd_talk_until" cs16-client/cl_dll/hud/scoreboard.cpp
set -euo pipefail
C=cs16-client

# 32. Options > Adv. Controls > View settings: viewmodel position sliders and
# switches for settings the client already had but no menu showed.
C="$C" python3 - <<'PY'
import os
C=os.environ["C"]
def edit(f,mark,pairs):
    s=open(C+f).read()
    if mark in s:
        return
    for a,b in pairs:
        assert s.count(a)==1,(f,a[:60])
        s=s.replace(a,b,1)
    open(C+f,"w").write(s)

edit("/cl_dll/view.cpp","viewmodel_offset_x",[
 ('\tV_CalcViewModelLag( pparams, view->origin, view->angles );\n',
  '\tV_CalcViewModelLag( pparams, view->origin, view->angles );\n\n'
  '\t// CS-Droid: viewmodel position (x = right, y = forward, z = up)\n'
  '\t{\n'
  '\t\tfloat ox = CVAR_GET_FLOAT( "viewmodel_offset_x" );\n'
  '\t\tfloat oy = CVAR_GET_FLOAT( "viewmodel_offset_y" );\n'
  '\t\tfloat oz = CVAR_GET_FLOAT( "viewmodel_offset_z" );\n'
  '\t\tfor( int k = 0; k < 3; k++ )\n'
  '\t\t\tview->origin[k] += pparams->right[k] * ox + pparams->forward[k] * oy + pparams->up[k] * oz;\n'
  '\t}\n'),
 ('\tscr_ofsx\t\t\t= gEngfuncs.pfnRegisterVariable',
  '\tgEngfuncs.pfnRegisterVariable( "viewmodel_offset_x", "0", FCVAR_ARCHIVE );\n'
  '\tgEngfuncs.pfnRegisterVariable( "viewmodel_offset_y", "0", FCVAR_ARCHIVE );\n'
  '\tgEngfuncs.pfnRegisterVariable( "viewmodel_offset_z", "0", FCVAR_ARCHIVE );\n'
  '\tscr_ofsx\t\t\t= gEngfuncs.pfnRegisterVariable'),
])

page='''class CCsdView : public CMenuFramework
{
public:
	CCsdView() : CMenuFramework( "CCsdView" ) { }

private:
	void _Init( void ) override;
	void _VidInit( void ) override;
	void SaveAndPop();
	void ResetOffsets();

	CMenuPicButton done, reset;
	CMenuSlider offs[3];
	CMenuCheckBox sway, bob, health, money;
};

static const char *csdOffCvar[3] = { "viewmodel_offset_x", "viewmodel_offset_y", "viewmodel_offset_z" };

void CCsdView::_VidInit()
{
	for( int i = 0; i < 3; i++ )
		offs[i].LinkCvar( csdOffCvar[i] );
	sway.LinkCvar( "cl_weaponlag" );
	bob.LinkCvar( "cl_viewbob" );
	health.LinkCvar( "scoreboard_showhealth" );
	money.LinkCvar( "scoreboard_showmoney" );
}

void CCsdView::ResetOffsets()
{
	for( int i = 0; i < 3; i++ )
	{
		EngFuncs::CvarSetValue( csdOffCvar[i], 0 );
		offs[i].LinkCvar( csdOffCvar[i] );
	}
}

void CCsdView::SaveAndPop()
{
	for( int i = 0; i < 3; i++ )
		offs[i].WriteCvar();
	sway.WriteCvar();
	bob.WriteCvar();
	health.WriteCvar();
	money.WriteCvar();
	Hide();
}

void CCsdView::_Init( void )
{
	static const char *names[3] = { "Weapon left / right", "Weapon back / forward", "Weapon down / up" };

	banner.SetPicture( ART_BANNER );
	AddItem( banner );

	for( int i = 0; i < 3; i++ )
	{
		offs[i].szName = L( names[i] );
		offs[i].Setup( -5.0f, 5.0f, 0.5f );
		offs[i].SetCoord( 72, 260 + i * 80 );
		AddItem( offs[i] );
	}

	sway.SetNameAndStatus( L( "Weapon sway" ), L( "Weapon lags slightly when you turn" ));
	sway.SetCoord( 480, 260 );
	bob.SetNameAndStatus( L( "View bob" ), L( "Weapon moves while you walk" ));
	bob.SetCoord( 480, 310 );
	health.SetNameAndStatus( L( "Scoreboard health" ), L( "Show health on the scoreboard" ));
	health.SetCoord( 480, 360 );
	money.SetNameAndStatus( L( "Scoreboard money" ), L( "Show money on the scoreboard" ));
	money.SetCoord( 480, 410 );
	AddItem( sway );
	AddItem( bob );
	AddItem( health );
	AddItem( money );

	reset.szName = L( "Reset weapon" );
	reset.SetPicture( PC_USE_DEFAULTS );
	reset.onReleased = VoidCb( &CCsdView::ResetOffsets );
	reset.SetCoord( 72, 560 );
	AddItem( reset );

	done.szName = L( "Done" );
	done.SetPicture( PC_DONE );
	done.onReleased = VoidCb( &CCsdView::SaveAndPop );
	done.SetCoord( 72, 710 );
	AddItem( done );
}

ADD_MENU( menu_csdview, CCsdView, UI_CsdView_Menu );

'''
edit("/3rdparty/mainui_cpp/menus/AdvancedControls.cpp","CCsdView",[
 ('class CAdvancedControls : public CMenuFramework\n', page+'class CAdvancedControls : public CMenuFramework\n'),
 ('\tCMenuPicButton done, inputDev;\n','\tCMenuPicButton done, inputDev, viewPage;\n'),
 ('\tAddItem( crosshair );\n','\tviewPage.SetNameAndStatus( L( "View settings" ), L( "Weapon position, sway, bob and scoreboard" ));\n\tviewPage.onReleased = UI_CsdView_Menu;\n\tviewPage.iFlags |= QMF_NOTIFY;\n\tviewPage.SetCoord( 480, 360 );\n\tAddItem( viewPage );\n\n\tAddItem( crosshair );\n'),
])
PY
grep -c viewmodel_offset $C/cl_dll/view.cpp
grep -c CCsdView $C/3rdparty/mainui_cpp/menus/AdvancedControls.cpp
# HUD per-frame work: don't redo lookups and parsing that haven't changed
set -euo pipefail
python3 - <<'PY'
import re
C="cs16-client/cl_dll/"
def edit(f,mark,pairs):
    s=open(C+f).read()
    if mark in s: return
    for a,b in pairs:
        assert s.count(a)==1,(f,a[:60])
        s=s.replace(a,b,1)
    open(C+f,"w").write(s)

# 1. HUD colour: parse the string only when it changes
edit("hud_redraw.cpp","csd_last_color",[
 ('\tint r, g, b;\n\n\tif (sscanf(m_pCvarColor->string',
  '\tint r, g, b;\n\n\tstatic char csd_last_color[32];\n\tif( !strncmp( csd_last_color, m_pCvarColor->string, sizeof( csd_last_color ) - 1 ) && csd_last_color[0] )\n\t\treturn;\n\tstrncpy( csd_last_color, m_pCvarColor->string, sizeof( csd_last_color ) - 1 );\n\n\tif (sscanf(m_pCvarColor->string'),
])

# 2. scoreboard: look the safe-area setting up once
p=C+"hud/scoreboard.cpp"; s=open(p).read()
old='cvar_t *touch_safearea = gEngfuncs.pfnGetCvarPointer( "touch_safearea" );'
if old in s and "static "+old not in s:
    open(p,"w").write(s.replace(old,"static "+old,1))

# 3. viewmodel offsets (only if View settings is applied): keep the cvar pointers
p=C+"view.cpp"; s=open(p).read()
if 'CVAR_GET_FLOAT( "viewmodel_offset_x" )' in s:
    for n in "xyz":
        s=s.replace('float o%s = CVAR_GET_FLOAT( "viewmodel_offset_%s" );'%(n,n),
            'static cvar_t *c%s = gEngfuncs.pfnGetCvarPointer( "viewmodel_offset_%s" );\n\t\tfloat o%s = c%s ? c%s->value : 0.0f;'%(n,n,n,n,n))
    open(p,"w").write(s)
PY
grep -c csd_last_color cs16-client/cl_dll/hud_redraw.cpp
