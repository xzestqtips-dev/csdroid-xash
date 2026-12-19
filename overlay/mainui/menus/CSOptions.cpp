/*
CSOptions.cpp - CS 1.6 style tabbed Options window

CS 1.6 keeps its Options dialog in GameUI code (no .res file), so this window
rebuilds it: Keyboard / Mouse / Audio / Video / Voice tabs, plus an Android tab
with the touch, gamepad and gyro screens. Sliders and checkboxes write their
cvars immediately; "Done" saves the config.
*/

#include <vector>

#include "Framework.h"
#include "BaseWindow.h"
#include "PicButton.h"
#include "Slider.h"
#include "CheckBox.h"
#include "keydefs.h"
#include "BaseMenu.h"
#include "Utils.h"

void UI_OptionsStock_Menu( void );

enum { TAB_KEYBOARD, TAB_MOUSE, TAB_AUDIO, TAB_VIDEO, TAB_VOICE, TAB_ANDROID, TAB_COUNT };

static const char *s_tabNames[TAB_COUNT] = { "Keyboard", "Mouse", "Audio", "Video", "Voice", "Android" };

#define WIN_W 800
#define WIN_H 560
#define TAB_H 34

class CMenuCSOptions : public CMenuBaseWindow
{
public:
	CMenuCSOptions() : CMenuBaseWindow( "CMenuCSOptions" ) { m_iTab = TAB_MOUSE; }

	void Draw() override;
	bool KeyDown( int key ) override;

private:
	void _Init() override;
	void _VidInit() override;

	void SelectTab( int t );
	void AddTo( int tab, CMenuBaseItem &item );
	void Slide( CMenuSlider &s, int tab, const char *name, const char *cvar, float lo, float hi, float step, int y );
	void Check( CMenuCheckBox &c, int tab, const char *name, const char *cvar, int y );
	void Button( int idx, int tab, const char *name, void (*fn)( void ), int y );

	int m_iTab;

	struct Entry { CMenuBaseItem *item; int tab; };
	std::vector<Entry> m_items;

	CMenuSlider sens, vol, mp3, suit, gamma, bright, viewsize, voiceScale;
	CMenuCheckBox rawInput, lookFilter, muteLost, voiceEnable;
	CMenuPicButton btn[10];
	CMenuPicButton done;
};

void CMenuCSOptions::AddTo( int tab, CMenuBaseItem &item )
{
	Entry e = { &item, tab };
	m_items.push_back( e );
	AddItem( item );
}

void CMenuCSOptions::Slide( CMenuSlider &s, int tab, const char *name, const char *cvar, float lo, float hi, float step, int y )
{
	s.szName = L( name );
	s.Setup( lo, hi, step );
	s.LinkCvar( cvar );
	s.onChanged = CMenuEditable::WriteCvarCb;
	s.SetCoord( 40, y );
	s.size.w = 420;
	AddTo( tab, s );
}

void CMenuCSOptions::Check( CMenuCheckBox &c, int tab, const char *name, const char *cvar, int y )
{
	c.szName = L( name );
	c.LinkCvar( cvar );
	c.onChanged = CMenuEditable::WriteCvarCb;
	c.SetCoord( 40, y );
	AddTo( tab, c );
}

void CMenuCSOptions::Button( int idx, int tab, const char *name, void (*fn)( void ), int y )
{
	btn[idx].SetNameAndStatus( name, "" );
	btn[idx].iFlags |= QMF_NOTIFY;
	btn[idx].onReleased = fn;
	btn[idx].SetCoord( 40, y );
	AddTo( tab, btn[idx] );
}

void CMenuCSOptions::_Init()
{
	iFlags |= QMF_DIALOG;
	bAllowDrag = false;

	// Keyboard
	Button( 0, TAB_KEYBOARD, "KEY BINDINGS...", UI_Controls_Menu, 90 );
	Button( 1, TAB_KEYBOARD, "ADVANCED CONTROLS...", UI_AdvControls_Menu, 140 );

	// Mouse
	Slide( sens, TAB_MOUSE, "Mouse sensitivity", "sensitivity", 0.0f, 20.0f, 0.1f, 90 );
	Check( rawInput, TAB_MOUSE, "Raw mouse input", "m_rawinput", 170 );
	Check( lookFilter, TAB_MOUSE, "Mouse filter", "look_filter", 220 );

	// Audio
	Slide( vol, TAB_AUDIO, "GameUI_SoundEffectVolume", "volume", 0.0f, 1.0f, 0.05f, 90 );
	Slide( mp3, TAB_AUDIO, "GameUI_MP3Volume", "MP3Volume", 0.0f, 1.0f, 0.05f, 150 );
	Slide( suit, TAB_AUDIO, "GameUI_HEVSuitVolume", "suitvolume", 0.0f, 1.0f, 0.05f, 210 );
	Check( muteLost, TAB_AUDIO, "Mute when inactive", "snd_mute_losefocus", 270 );

	// Video
	Slide( gamma, TAB_VIDEO, "Gamma", "gamma", 0.0f, 1.0f, 0.025f, 90 );
	Slide( bright, TAB_VIDEO, "Brightness", "brightness", 0.0f, 1.0f, 0.025f, 150 );
	Slide( viewsize, TAB_VIDEO, "Screen size", "viewsize", 30.0f, 120.0f, 10.0f, 210 );
	Button( 2, TAB_VIDEO, "VIDEO MODES...", UI_Video_Menu, 280 );
	Button( 3, TAB_VIDEO, "ADVANCED VIDEO...", UI_VidOptions_Menu, 330 );

	// Voice
	Check( voiceEnable, TAB_VOICE, "Enable voice", "voice_enable", 90 );
	Slide( voiceScale, TAB_VOICE, "Voice volume", "voice_scale", 0.0f, 1.0f, 0.05f, 150 );

	// Android
	Button( 4, TAB_ANDROID, "TOUCH...", UI_Touch_Menu, 90 );
	Button( 5, TAB_ANDROID, "GAMEPAD...", UI_GamePad_Menu, 140 );
	Button( 6, TAB_ANDROID, "GYROSCOPE...", UI_MobileGyro_Menu, 190 );
	Button( 7, TAB_ANDROID, "INPUT DEVICES...", UI_InputDevices_Menu, 240 );
	Button( 8, TAB_ANDROID, "CLASSIC OPTIONS MENU...", UI_OptionsStock_Menu, 310 );

	done.SetNameAndStatus( "DONE", "" );
	done.iFlags |= QMF_NOTIFY;
	done.onReleased = VoidCb( &CMenuCSOptions::SaveAndPopMenu );
	done.SetCoord( WIN_W - 200, WIN_H - 60 );
	AddItem( done );

	SelectTab( m_iTab );
}

void CMenuCSOptions::_VidInit()
{
	SetRect( 112, 90, WIN_W, WIN_H );
	pos.x += uiStatic.xOffset;
	pos.y += uiStatic.yOffset;

	SelectTab( m_iTab );
}

void CMenuCSOptions::SelectTab( int t )
{
	m_iTab = t;

	for( size_t i = 0; i < m_items.size(); i++ )
		m_items[i].item->SetVisibility( m_items[i].tab == t );
}

bool CMenuCSOptions::KeyDown( int key )
{
	if( UI::Key::IsLeftMouse( key ))
	{
		const int th = (int)( TAB_H * uiStatic.scaleY );

		if( uiStatic.cursorY >= m_scPos.y && uiStatic.cursorY < m_scPos.y + th &&
			uiStatic.cursorX >= m_scPos.x && uiStatic.cursorX < m_scPos.x + m_scSize.w )
		{
			int t = ( uiStatic.cursorX - m_scPos.x ) * TAB_COUNT / m_scSize.w;

			if( t >= 0 && t < TAB_COUNT )
				SelectTab( t );

			return true;
		}
	}

	return CMenuBaseWindow::KeyDown( key );
}

void CMenuCSOptions::Draw()
{
	const int th = (int)( TAB_H * uiStatic.scaleY );
	const int tw = m_scSize.w / TAB_COUNT;

	EngFuncs::FillRGBA( m_scPos.x, m_scPos.y, m_scSize.w, m_scSize.h, 40, 44, 32, 240 );

	for( int i = 0; i < TAB_COUNT; i++ )
	{
		const bool sel = ( i == m_iTab );
		const int x = m_scPos.x + i * tw;

		if( sel )
			EngFuncs::FillRGBA( x, m_scPos.y, tw, th, 96, 110, 84, 255 );
		else
			EngFuncs::FillRGBA( x, m_scPos.y, tw, th, 62, 72, 54, 255 );

		UI_DrawRectangle( x, m_scPos.y, tw, th, 0xFF889880 );
		UI_DrawString( uiStatic.hDefaultFont, x, m_scPos.y, tw, th, s_tabNames[i],
			sel ? 0xFFFFFFFF : 0xFFC8D0B8, (int)( 20 * uiStatic.scaleY ), QM_CENTER, ETF_NOSIZELIMIT | ETF_FORCECOL );
	}

	UI_DrawRectangle( m_scPos, m_scSize, 0xFF889880 );

	CMenuBaseWindow::Draw();
}

ADD_MENU( menu_cs_options, CMenuCSOptions, UI_Options_Menu );
