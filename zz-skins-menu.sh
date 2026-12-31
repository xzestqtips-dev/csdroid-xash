#!/bin/bash
# Options > Skins: scrollable weapon list (each one drops down to its skins) with a live preview.
# Needs zz-skins.sh. Run from the directory holding cs16-client/.
set -euo pipefail
M=cs16-client/3rdparty/mainui_cpp/menus

cat > $M/CsdSkins.cpp <<'CPP'
// CS-Droid: weapon skin menu. Writes the csd_skin_<weapon> cvars used by the client.
#include "extdll_menu.h"
#include "BaseMenu.h"
#include "PicButton.h"
#include "PlayerModelView.h"
#include "Framework.h"
#include "keydefs.h"
#include "Utils.h"

namespace
{
const char * const kId[] = { "ak47", "aug", "awp", "c4", "deagle", "elite", "famas", "fiveseven", "flashbang",
	"g3sg1", "galil", "glock18", "hegrenade", "knife", "m249", "m3", "m4a1", "mac10", "mp5", "p228", "p90",
	"scout", "sg550", "sg552", "smokegrenade", "tmp", "ump45", "usp", "xm1014" };
const char * const kName[] = { "AK-47", "AUG", "AWP", "C4", "Desert Eagle", "Dual Elites", "FAMAS", "Five-seveN",
	"Flashbang", "G3SG1", "Galil", "Glock 18", "HE Grenade", "Knife", "M249", "M3", "M4A1", "MAC-10", "MP5",
	"P228", "P90", "Scout", "SG 550", "SG 552", "Smoke Grenade", "TMP", "UMP45", "USP", "XM1014" };
const int WEAPONS = sizeof( kId ) / sizeof( kId[0] );
const int CSD_MAX_SKINS = 64;

// list area in the menu's virtual 768-high space, to the right of the buttons
const int LIST_X = 330, LIST_Y = 230, LIST_W = 320, LIST_H = 450, ROW_H = 45;
}

class CCsdSkins : public CMenuFramework
{
public:
	CCsdSkins() : CMenuFramework( "CCsdSkins" ) { }

	void Show() override;
	void Draw() override;
	bool KeyDown( int key ) override;
	bool KeyUp( int key ) override;

private:
	void _Init() override;
	void _VidInit() override;
	void Open( int weapon );
	void Tap( int row );
	void DrawPreview( int x, int y, int w, int h );

	int Rows() const { return WEAPONS + ( m_open >= 0 ? m_count + 1 : 0 ); } // +1: Default
	// which weapon a row belongs to; skin is -2 for the weapon itself, -1 for Default
	void Row( int row, int &weapon, int &skin ) const
	{
		skin = -2;
		weapon = row;
		if( m_open < 0 || row <= m_open )
			return;
		if( row <= m_open + m_count + 1 )
		{
			weapon = m_open;
			skin = row - m_open - 2;
		}
		else weapon = row - m_count - 1;
	}

	int X( int v ) const { return m_scPos.x + (int)( v * uiStatic.scaleX ); }
	int Y( int v ) const { return m_scPos.y + (int)( v * uiStatic.scaleY ); }
	int RowH() const { return (int)( ROW_H * uiStatic.scaleY ); }
	int ListY() const { return Y( LIST_Y ); }
	int ListW() const { return (int)( LIST_W * uiStatic.scaleX ); }
	int Visible() const { return LIST_H / ROW_H; }
	bool InList() const { return UI_CursorInRect( X( LIST_X ), ListY(), ListW(), Visible() * RowH() ); }

	void Text( int x, int y, int w, int h, const char *s, unsigned int color, int just = QM_LEFT )
	{
		UI_DrawString( uiStatic.hDefaultFont, x, y, w, h, s, color, h / 2, just, ETF_NOSIZELIMIT | ETF_FORCECOL );
	}

	char m_skins[CSD_MAX_SKINS][64];
	char m_path[256]; // model currently in the preview
	int m_count = 0, m_open = -1, m_weapon = 0, m_top = 0, m_downY = 0, m_downTop = 0;
	bool m_down = false;
};

void CCsdSkins::_Init()
{
	banner.szName = L( "Weapon Skins" );
	AddItem( banner );
	AddButton( L( "Done" ), L( "Go back to Options" ), PC_DONE, VoidCb( &CCsdSkins::Hide ) );
}

void CCsdSkins::_VidInit()
{
	m_path[0] = 0;
}

void CCsdSkins::Show()
{
	CMenuFramework::Show();
	m_path[0] = 0;
	m_down = false;
	if( m_open >= 0 )
		Open( m_open ); // files may have changed
}

void CCsdSkins::Open( int weapon )
{
	m_open = m_weapon = weapon;
	m_count = 0;

	char pattern[128];
	snprintf( pattern, sizeof( pattern ), "skins/%s/*.mdl", kId[weapon] );
	int num = 0;
	char **files = EngFuncs::GetFilesList( pattern, &num, 1 );

	for( int i = 0; i < num && m_count < CSD_MAX_SKINS; i++ )
	{
		const char *slash = strrchr( files[i], '/' );
		char name[64];
		snprintf( name, sizeof( name ), "%s", slash ? slash + 1 : files[i] );
		if( char *dot = strrchr( name, '.' ))
			*dot = 0;

		// "nameT.mdl" next to "name.mdl" holds textures, it is not a skin
		const size_t len = strlen( name );
		bool textures = false;
		if( len > 1 && ( name[len - 1] == 't' || name[len - 1] == 'T' ))
		{
			char base[256];
			snprintf( base, sizeof( base ), "%.*s.mdl", (int)( strlen( files[i] ) - 5 ), files[i] );
			for( int j = 0; j < num; j++ )
				if( !strcmp( files[j], base ))
					textures = true;
		}
		if( !textures )
			strcpy( m_skins[m_count++], name );
	}
}

void CCsdSkins::Tap( int row )
{
	if( row < 0 || row >= Rows( ))
		return;

	int weapon, skin;
	Row( row, weapon, skin );

	if( skin == -2 )
	{
		if( weapon == m_open )
			m_open = -1;
		else
		{
			Open( weapon );
			// keep the opened weapon near the top so its skins are in view
			m_top = weapon;
		}
		m_weapon = weapon;
		return;
	}

	char cvar[64];
	snprintf( cvar, sizeof( cvar ), "csd_skin_%s", kId[weapon] );
	EngFuncs::CvarSetString( cvar, skin < 0 ? "" : m_skins[skin] );
}

void CCsdSkins::DrawPreview( int x, int y, int w, int h )
{
	UI_FillRect( x, y, w, h, uiInputBgColor );
	UI_DrawRectangle( x, y, w, h, uiInputFgColor );

	char cvar[64], path[256];
	snprintf( cvar, sizeof( cvar ), "csd_skin_%s", kId[m_weapon] );
	const char *skin = EngFuncs::GetCvarString( cvar );
	if( skin[0] )
		snprintf( path, sizeof( path ), "skins/%s/%s.mdl", kId[m_weapon], skin );
	else snprintf( path, sizeof( path ), "models/v_%s.mdl", kId[m_weapon] );

	cl_entity_t *ent = EngFuncs::GetPlayerModel();
	if( !ent )
		return;

	if( strcmp( path, m_path ))
	{
		snprintf( m_path, sizeof( m_path ), "%s", path );
		memset( &ent->curstate, 0, sizeof( ent->curstate ));
		memset( &ent->latched, 0, sizeof( ent->latched ));
		ent->model = NULL;
		ent->index = 0;
		ent->player = false;
		ent->curstate.number = 1;
		ent->curstate.animtime = gpGlobals->time;
		ent->curstate.framerate = 1.0f;
		ent->curstate.scale = 1.0f;
		ent->curstate.effects = EF_FULLBRIGHT;
		ent->curstate.rendermode = kRenderNormal;
		ent->curstate.renderamt = 255;
		for( int i = 0; i < 3; i++ )
			ent->origin[i] = ent->curstate.origin[i] = ent->angles[i] = ent->curstate.angles[i] = 0.0f;
		EngFuncs::SetModel( ent, path );
	}

	if( !ent->model )
	{
		Text( x, y + h / 2 - RowH() / 2, w, RowH(), "No preview", uiColorHelp, QM_CENTER );
		return;
	}

	// the camera sits where the player's eyes are, so it looks like it does in game
	ref_viewpass_t view;
	memset( &view, 0, sizeof( view ));
	view.viewport[0] = x;
	view.viewport[1] = y;
	view.viewport[2] = w;
	view.viewport[3] = h;
	view.fov_x = 90.0f;
	view.fov_y = atan( tan( DEG2RAD( view.fov_x ) * 0.5f ) * h / w ) * 360.0f / M_PI;

	EngFuncs::ClearScene();
	EngFuncs::CL_CreateVisibleEntity( ET_NORMAL, ent );
	EngFuncs::RenderScene( &view );
}

void CCsdSkins::Draw()
{
	CMenuFramework::Draw(); // game background, banner, Done button

	const int rh = RowH(), ly = ListY(), lx = X( LIST_X ), lw = ListW(), vis = Visible();

	UI_FillRect( lx, ly, lw, vis * rh, uiInputBgColor );
	UI_DrawRectangle( lx, ly, lw, vis * rh, uiInputFgColor );

	// drag to scroll
	if( m_down )
		m_top = m_downTop + ( m_downY - uiStatic.cursorY ) / rh;
	m_top = bound( 0, m_top, Q_max( 0, Rows() - vis ));

	for( int i = 0; i < vis && m_top + i < Rows(); i++ )
	{
		int weapon, skin;
		Row( m_top + i, weapon, skin );

		char cvar[64], label[96];
		snprintf( cvar, sizeof( cvar ), "csd_skin_%s", kId[weapon] );
		const char *current = EngFuncs::GetCvarString( cvar );
		const int y = ly + i * rh;

		if( skin == -2 )
		{
			snprintf( label, sizeof( label ), "%s %s", weapon == m_open ? "-" : "+", kName[weapon] );
			Text( lx + 8, y, lw - 16, rh, label, uiPromptTextColor );
		}
		else
		{
			const char *name = skin < 0 ? "" : m_skins[skin];
			const bool picked = !strcmp( current, name );
			if( picked )
				UI_FillRect( lx + 2, y, lw - 4, rh, uiInputFgColor );
			Text( lx + 32, y, lw - 40, rh, skin < 0 ? "Default" : name, picked ? uiColorWhite : uiColorHelp );
		}
	}

	const int px = lx + lw + (int)( 20 * uiStatic.scaleX );
	DrawPreview( px, ly, gpGlobals->scrWidth - px - (int)( 40 * uiStatic.scaleX ), vis * rh );
}

bool CCsdSkins::KeyDown( int key )
{
	if( key == K_MWHEELUP || key == K_MWHEELDOWN )
	{
		m_top += key == K_MWHEELUP ? -1 : 1;
		return true;
	}

	if( UI::Key::IsLeftMouse( key ) && InList( ))
	{
		m_down = true;
		m_downY = uiStatic.cursorY;
		m_downTop = m_top;
		return true;
	}

	return CMenuFramework::KeyDown( key ); // Done button and Escape
}

bool CCsdSkins::KeyUp( int key )
{
	if( m_down && UI::Key::IsLeftMouse( key ))
	{
		m_down = false;
		int move = uiStatic.cursorY - m_downY;
		if( move < 0 )
			move = -move;
		if( move < RowH() / 3 ) // a tap, not a scroll
			Tap( m_top + ( uiStatic.cursorY - ListY( )) / RowH( ));
		return true;
	}

	return CMenuFramework::KeyUp( key );
}

ADD_MENU( menu_csd_skins, CCsdSkins, UI_CsdSkins_Menu );
CPP

python3 - <<'PY'
p = "cs16-client/3rdparty/mainui_cpp/menus/Configuration.cpp"
s = open(p, "rb").read()
if b"UI_CsdSkins_Menu" not in s:
    nl = b"\r\n" if b"\r\n" in s else b"\n"
    for old, new in (
        (b"class CMenuOptions: public CMenuFramework", b"void UI_CsdSkins_Menu( void );" + nl + nl + b"class CMenuOptions: public CMenuFramework"),
        (b'\tAddButton( L( "Done" )', b'\tAddButton( "Skins", "Choose weapon skins.", "", UI_CsdSkins_Menu, QMF_NOTIFY );' + nl + b'\tAddButton( L( "Done" )'),
    ):
        if s.count(old) != 1:
            raise SystemExit("skins-menu: anchor not found in " + p)
        s = s.replace(old, new)
    open(p, "wb").write(s)
print("ok skins menu")
PY
