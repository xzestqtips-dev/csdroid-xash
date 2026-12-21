// Steam CS 1.6 "Options" dialog: one movable window with tabs.
// Control positions are the ones in Valve's resource/OptionsSub*.res layouts
// (512x406 dialog), scaled by 1.5. OK applies and closes, Cancel discards.
// The Keyboard tab edits bindings live, like the stock Controls page does.
#include "Framework.h"
#include "Field.h"
#include "YesNoMessageBox.h"
#include "KbActListModel.h"
#include "keydefs.h"
#include "Utils.h"
#include "BMPUtils.h"
#include "kbutton.h"

namespace
{
const int DLG_W = 512, DLG_H = 406, PAGE_X = 8, PAGE_Y = 52;

enum { TAB_MULTI, TAB_KEYBOARD, TAB_MOUSE, TAB_AUDIO, TAB_VIDEO, TAB_VOICE, TAB_COUNT };
// the "Advanced" dialogs; their controls use these as their tab number
enum { POP_MULTI = TAB_COUNT, POP_KEYS, POP_VIDEO };
const int POP_X = 56, POP_Y = 66, POP_W = 400, POP_H = 290, POP_OK = 280, POP_CANCEL = 368, POP_BTN_Y = 320;
const char * const kTabs[] = { "Multiplayer", "Keyboard", "Mouse", "Audio", "Video", "Voice" };
const int TAB_W = 82;

// OPT_KBUTTON: a +mlook / +jlook state. OPT_BOOST: raises the mic auto-gain limit
// OPT_WINDOW: ticked when the "fullscreen" cvar is 0. OPT_CONSOLE: runs ui_allowconsole (the engine can only turn it on)
enum { OPT_CHECK, OPT_INVERT, OPT_SLIDER, OPT_KBUTTON, OPT_OFF, OPT_WINDOW, OPT_CONSOLE }; // OPT_OFF: shown like Steam, but nothing on this platform to change
struct Opt { int tab, type; const char *label, *cvar; int x, y, w; float lo, hi; bool num = false; };
const Opt kOpts[] =
{
	{ TAB_MULTI, OPT_CHECK, "Translucent", "cl_crosshair_translucent", 346, 217, 122, 0, 1 },
	{ TAB_MULTI, OPT_CHECK, "Dynamic crosshair", "cl_dynamiccrosshair", 346, 240, 140, 0, 1 },

	{ TAB_MOUSE, OPT_INVERT, "Reverse mouse", "m_pitch", 36, 32, 155, 0, 1 },
	{ TAB_MOUSE, OPT_KBUTTON, "Mouse look", "in_mlook", 36, 54, 155, 0, 1 },
	{ TAB_MOUSE, OPT_CHECK, "Mouse filter", "look_filter", 36, 76, 155, 0, 1 },
	{ TAB_MOUSE, OPT_CHECK, "Joystick", "joy_enable", 36, 98, 155, 0, 1 },
	{ TAB_MOUSE, OPT_KBUTTON, "Joystick look", "in_jlook", 36, 120, 155, 0, 1 },
	{ TAB_MOUSE, OPT_CHECK, "Auto-Aim", "sv_aim", 36, 142, 155, 0, 1 },
	{ TAB_MOUSE, OPT_CHECK, "Raw mouse input", "m_rawinput", 36, 162, 155, 0, 1 },
	{ TAB_MOUSE, OPT_SLIDER, "Mouse sensitivity", "sensitivity", 40, 222, 272, 0.2f, 20, true },

	{ TAB_AUDIO, OPT_SLIDER, "Sound effects volume", "volume", 40, 50, 272, 0, 1 },
	{ TAB_AUDIO, OPT_SLIDER, "MP3 volume", "MP3Volume", 40, 110, 272, 0, 1 },
	{ TAB_AUDIO, OPT_SLIDER, "HEV suit volume", "suitvolume", 40, 170, 272, 0, 1 },
	{ TAB_AUDIO, OPT_OFF, "Enable EAX Hardware Support", "", 40, 220, 272, 0, 1 },

	{ TAB_VIDEO, OPT_CHECK, "Wait for vertical sync", "gl_vsync", 248, 70, 240, 0, 1 },
	{ TAB_VIDEO, OPT_CHECK, "Enable HD models if available", "cl_himodels", 248, 95, 240, 0, 1 },
	{ TAB_VIDEO, OPT_WINDOW, "Run in a window", "fullscreen", 248, 45, 240, 0, 1 },
	{ TAB_VIDEO, OPT_CHECK, "Allow custom addon content", "fs_mount_addon", 248, 120, 240, 0, 1 },
	{ TAB_VIDEO, OPT_OFF, "Low video quality", "", 248, 145, 240, 0, 1 },
	{ TAB_VIDEO, OPT_OFF, "Disable multitexturing", "", 248, 170, 240, 0, 1 },
	{ TAB_VIDEO, OPT_CHECK, "Stretch aspect", "csd_stretch", 248, 195, 240, 0, 1 },
	{ TAB_VIDEO, OPT_SLIDER, "Gamma", "gamma", 40, 160, 160, 1.8f, 3 },
	{ TAB_VIDEO, OPT_SLIDER, "Brightness", "brightness", 40, 227, 160, 0, 3 },

	{ TAB_VOICE, OPT_CHECK, "Enable voice in this game", "voice_enable", 33, 32, 300, 0, 1 },
	{ TAB_VOICE, OPT_CHECK, "Boost microphone gain", "voice_mic_boost", 33, 212, 250, 0, 1 },
	{ TAB_VOICE, OPT_SLIDER, "Voice transmit volume", "voice_transmit_scale", 40, 94, 160, 0, 1 },
	{ TAB_VOICE, OPT_SLIDER, "Voice receive volume", "voice_scale", 246, 94, 160, 0, 2 },
	{ TAB_VOICE, OPT_SLIDER, "Suppression volume", "voice_overdrive", 246, 164, 160, 0, 1 },

	{ POP_MULTI, OPT_CHECK, "Switch to picked-up weapons", "_cl_autowepswitch", 70, 40, 320, 0, 1 },
	{ POP_MULTI, OPT_CHECK, "Center player names", "hud_centerid", 70, 66, 320, 0, 1 },
	{ POP_MULTI, OPT_CHECK, "Use graphical menus", "_vgui_menus", 70, 92, 320, 0, 1 },
	{ POP_MULTI, OPT_CHECK, "Right-handed weapons", "cl_righthand", 70, 118, 320, 0, 1 },
	{ POP_MULTI, OPT_CHECK, "Hide the message of the day", "cl_hide_motd", 70, 144, 320, 0, 1 },
	{ POP_MULTI, OPT_CHECK, "Show weather effects", "cl_weather", 70, 170, 320, 0, 1 },
	{ POP_MULTI, OPT_CHECK, "Use minimal player models", "cl_minmodels", 70, 196, 320, 0, 1 },

	{ POP_KEYS, OPT_CHECK, "Fast weapon switch", "hud_fastswitch", 70, 60, 320, 0, 1 },
	{ POP_KEYS, OPT_CONSOLE, "Enable developer console", "", 70, 90, 320, 0, 1 },

	{ POP_VIDEO, OPT_OFF, "Adjust FOV for widescreen", "", 70, 36, 320, 0, 1 },
	{ POP_VIDEO, OPT_SLIDER, "FOV angle", "default_fov", 70, 88, 240, 70, 100, true },
	{ POP_VIDEO, OPT_SLIDER, "FOV angle for view model", "viewmodel_fov", 70, 148, 240, 54, 100, true },
	{ POP_VIDEO, OPT_CHECK, "Detail Textures", "r_detailtextures", 70, 196, 320, 0, 1 },
};
const int OPT_COUNT = sizeof( kOpts ) / sizeof( kOpts[0] );

// buttons that open an "Advanced" dialog
struct Link { int tab; const char *label; int x, y, w, popup; };
const Link kLinks[] =
{
	{ TAB_MULTI, "Advanced...", 38, 261, 140, POP_MULTI },
	{ TAB_VIDEO, "Advanced...", 255, 229, 168, POP_VIDEO },
};
const int LINK_COUNT = sizeof( kLinks ) / sizeof( kLinks[0] );

// drop-down lists; value[] is what gets written to the cvar
struct Combo { int tab; const char *cvar; int x, y, w, count; const char * const *text, * const *value; };
const char * const kXhairSizeText[] = { "Auto", "Small", "Medium", "Large" };
const char * const kXhairSizeValue[] = { "auto", "small", "medium", "large" };
const char * const kXhairColorText[] = { "Green", "Red", "Blue", "Yellow", "Light blue" };
const char * const kXhairColorValue[] = { "50 250 50", "250 50 50", "50 50 250", "250 250 50", "50 250 250" };
const char * const kSprayColorText[] = { "Orange", "Yellow", "Blue", "Pink", "Green", "Red", "Brown", "Light gray", "Dark gray" };
const char * const kSprayColorValue[] = { "255 120 24", "225 180 24", "0 60 255", "255 0 172", "0 167 0", "255 43 0", "123 73 0", "200 200 200", "100 100 100" };
const char * const kQualityText[] = { "High", "Medium", "Low" };
// room_hires: 2 = 44 kHz, 1 = 22 kHz, 0 = lowest
const char * const kQualityValue[] = { "2", "1", "0" };
const char * const kAspectText[] = { "Normal (4:3)", "Widescreen (16:9)", "Widescreen (16:10)", "Other" };
enum { CB_XSIZE, CB_XCOLOR, CB_SPRAY, CB_SPRAYCOLOR, CB_ASPECT, CB_RES, CB_QUALITY, COMBO_COUNT };

// filled when the window opens
const int MAX_LIST = 64;
char sprayName[MAX_LIST][64], resName[MAX_LIST][48];
bool sprayPng[MAX_LIST];
const char *sprayList[MAX_LIST], *resList[MAX_LIST];
int resMode[MAX_LIST]; // engine mode number for each row of the resolution list

Combo kCombos[COMBO_COUNT] =
{
	{ TAB_MULTI, "cl_crosshair_size", 353, 156, 122, 4, kXhairSizeText, kXhairSizeValue },
	{ TAB_MULTI, "cl_crosshair_color", 353, 190, 122, 5, kXhairColorText, kXhairColorValue },
	{ TAB_MULTI, "cl_logofile", 112, 120, 124, 0, sprayList, sprayList },
	{ TAB_MULTI, "cl_logocolor", 112, 160, 124, 9, kSprayColorText, kSprayColorValue },
	{ TAB_VIDEO, NULL, 40, 105, 160, 4, kAspectText, NULL },
	{ TAB_VIDEO, NULL, 40, 52, 160, 0, resList, NULL },
	{ TAB_AUDIO, "room_hires", 40, 274, 160, 3, kQualityText, kQualityValue },
};
const int COMBO_H = 22, COMBO_ROW = 20, COMBO_SHOW = 8;

static int AspectOf( const char *mode )
{
	int w = 0, h = 0;

	if( !mode || sscanf( mode, "%d x %d", &w, &h ) != 2 )
		if( !mode || sscanf( mode, "%dx%d", &w, &h ) != 2 )
			return 3;
	if( h <= 0 ) return 3;

	float r = (float)w / h;
	if( fabs( r - 4.0f / 3 ) < 0.03f ) return 0;
	if( fabs( r - 16.0f / 9 ) < 0.03f ) return 1;
	if( fabs( r - 1.6f ) < 0.03f ) return 2;
	return 3;
}

// static text
struct Label { int tab; const char *text; int x, y; };
const Label kLabels[] =
{
	{ TAB_MULTI, "Player name", 40, 28 },
	{ TAB_MULTI, "Admin/VIP password", 282, 28 },
	{ TAB_MULTI, "Crosshair", 284, 94 },
	{ TAB_MULTI, "Spraypaint image", 40, 94 },
	{ TAB_MULTI, "Changes to your spraypaint image take", 40, 190 },
	{ TAB_MULTI, "effect when you join a server.", 40, 206 },
	{ TAB_VIDEO, "Resolution", 40, 28 },
	{ TAB_AUDIO, "Sound quality", 40, 250 },
	{ TAB_VIDEO, "Aspect ratio", 40, 80 },
	{ TAB_MOUSE, "Reverse mouse up-down axis", 200, 35 },
	{ TAB_MOUSE, "Use the mouse to look around", 200, 57 },
	{ TAB_MOUSE, "Smooth out mouse movement", 200, 79 },
	{ TAB_MOUSE, "Enable the joystick", 200, 101 },
	{ TAB_MOUSE, "Use the joystick to look around", 200, 123 },
	{ TAB_MOUSE, "Aims at enemies automatically.", 200, 145 },
	{ TAB_MOUSE, "Directly access mouse data", 200, 165 },
};
const int LABEL_COUNT = sizeof( kLabels ) / sizeof( kLabels[0] );

// Keyboard tab: action list over kb_act.lst
const int KEY_X = PAGE_X + 10, KEY_Y = PAGE_Y + 30, KEY_W = 470, KEY_ROW = 20, KEY_ROWS = 11;
const int KEY_BTN_Y = PAGE_Y + 270;

static void Plain( char *out, const char *in, size_t len )
{
	size_t n = 0;
	for( ; *in && n + 1 < len; in++ )
	{
		if( *in == '^' && in[1] >= '0' && in[1] <= '9' ) { in++; continue; }
		out[n++] = *in;
	}
	out[n] = 0;
}

// keep user text from breaking out of a quoted console command
static void Clean( char *out, const char *in, size_t len )
{
	size_t n = 0;
	for( ; *in && n + 1 < len; in++ )
		if( *in != '"' && *in != ';' && *in != '\n' )
			out[n++] = *in;
	out[n] = 0;
}

const int OK_X = 290, CANCEL_X = 362, APPLY_X = 434, BOTTOM_Y = 374, BTN_W = 70, BTN_H = 24;

class CCsdOptions : public CMenuBaseWindow
{
public:
	CCsdOptions() : CMenuBaseWindow( "CCsdOptions" ), m_keys( CMenuKbActListModel::VIEW_BINDINGS ) { }

	void Show() override;
	void Draw() override;
	bool KeyDown( int key ) override;
	bool KeyUp( int key ) override;

private:
	void _Init() override;
	void _VidInit() override;
	void Load();
	void Apply();
	void ApplyOpts( int tab ); // -1 for all
	void DrawOpts( int tab );
	bool ClickOpts( int tab );
	void OpenPopup( int popup );
	void ClosePopup( bool keep );
	void SaveKeys();
	void Cancel();
	void LoadLists();
	void Pick( int combo, int row );
	void FilterModes( int aspect );
	void WriteSpray();
	void DrawSpray();
	int ComboRows( const Combo &c ) { return c.count < COMBO_SHOW ? c.count : COMBO_SHOW; }
	// lists near the bottom open upwards
	int ListY( const Combo &c )
	{
		int y = PAGE_Y + c.y + COMBO_H, h = ComboRows( c ) * COMBO_ROW + 4;
		return y + h > DLG_H ? PAGE_Y + c.y - h : y;
	}

	// keyboard tab
	void DrawKeyboard();
	void ResetKeys();
	void UnbindKey( const char *command );
	void StartGrab( bool fromClick );
	const char *SelectedBind();

	// dialog units to screen
	float SX() { return uiStatic.scaleX * 1.5f; }
	float SY() { return uiStatic.scaleY * 1.5f; }
	int X( int v ) { return m_scPos.x + (int)( v * SX() ); }
	int Y( int v ) { return m_scPos.y + (int)( v * SY() ); }
	int W( int v ) { return (int)( v * SX() ); }
	int H( int v ) { return (int)( v * SY() ); }
	bool Over( int x, int y, int w, int h ) { return UI_CursorInRect( X( x ), Y( y ), W( w ), H( h )); }
	void Text( int x, int y, int w, int h, const char *s, unsigned int col, int just = QM_LEFT )
	{
		UI_DrawString( uiStatic.hDefaultFont, X( x ), Y( y ), W( w ), H( h ), s, col, H( 13 ),
			just, ETF_NOSIZELIMIT | ETF_FORCECOL );
	}
	void Panel( int x, int y, int w, int h, bool sunken, unsigned int fill )
	{
		UI_DrawSteamBevel( X( x ), Y( y ), W( w ), H( h ), sunken, fill );
	}
	void Button( int x, int y, int w, int h, const char *s )
	{
		Panel( x, y, w, h, false, Over( x, y, w, h ) ? STEAM_BG_LIGHT : STEAM_BG );
		Text( x, y, w, h, s, STEAM_TEXT, QM_CENTER );
	}

	float Value( const char *cvar )
	{
		for( int i = 0; i < OPT_COUNT; i++ )
			if( !strcmp( kOpts[i].cvar, cvar )) return m_value[i];
		return 0;
	}

	CMenuField m_name, m_pass;
	CMenuYesNoMessageBox m_confirmKeys;
	CMenuKbActListModel m_keys;
	float m_value[OPT_COUNT];
	bool m_changed[OPT_COUNT];
	int m_combo[COMBO_COUNT];
	bool m_comboChanged[COMBO_COUNT];
	char m_oldName[64];
	int m_tab, m_slide, m_offX, m_offY, m_dragX, m_dragY;
	int m_openCombo;
	int m_keyTop, m_keySel, m_keyDownY, m_keyTopStart;
	bool m_keyDown, m_grab, m_grabIgnore, m_keysChanged;
	bool m_dragging;
	int m_listTop, m_listDownY, m_listTopStart;
	bool m_listDown;
	HIMAGE m_spray;
	int m_popup;
	float m_popValue[OPT_COUNT];
	bool m_popChanged[OPT_COUNT];
	char m_binds[256][128];
};

void CCsdOptions::_Init()
{
	m_tab = TAB_MULTI;
	m_slide = -1;
	m_offX = m_offY = 0;
	m_dragging = false;
	m_openCombo = -1;
	m_keyTop = 0;
	m_keySel = -1;
	m_keyDown = m_grab = m_grabIgnore = m_keysChanged = false;
	m_popup = 0;

	m_name.szName = "";
	m_name.iMaxLength = 31;
	AddItem( m_name );

	m_pass.szName = "";
	m_pass.iMaxLength = 31;
	m_pass.bHideInput = true;
	AddItem( m_pass );

	m_confirmKeys.SetMessage( "Reset all keys to their default settings?" );
	m_confirmKeys.onPositive = VoidCb( &CCsdOptions::ResetKeys );
	m_confirmKeys.Link( this );
}

void CCsdOptions::_VidInit()
{
	int w = DLG_W * 3 / 2, h = DLG_H * 3 / 2;

	pos.x = uiStatic.xOffset + ( uiStatic.width - w ) / 2 + m_offX;
	pos.y = uiStatic.yOffset + ( 768 - h ) / 2 + m_offY;
	size.w = w;
	size.h = h;

	m_name.SetRect(( PAGE_X + 40 ) * 3 / 2, ( PAGE_Y + 52 ) * 3 / 2, 196 * 3 / 2, 36 );
	m_pass.SetRect(( PAGE_X + 282 ) * 3 / 2, ( PAGE_Y + 52 ) * 3 / 2, 192 * 3 / 2, 36 );

	CalcPosition();
	CalcSizes();
}

void CCsdOptions::Load()
{
	for( int i = 0; i < OPT_COUNT; i++ )
	{
		float v = kOpts[i].type == OPT_OFF ? 0 : EngFuncs::GetCvarFloat( kOpts[i].cvar );

		if( kOpts[i].type == OPT_CHECK ) v = v != 0;
		else if( kOpts[i].type == OPT_KBUTTON )
		{
			kbutton_t *b = (kbutton_t *)EngFuncs::KEY_GetState( kOpts[i].cvar );
			v = b ? ( b->state & 1 ) : 1;
		}
		else if( kOpts[i].type == OPT_INVERT ) v = v < 0;
		else if( kOpts[i].type == OPT_WINDOW ) v = v == 0;
		else if( kOpts[i].type == OPT_CONSOLE ) v = gpGlobals->developer != 0;
		m_value[i] = v;
		m_changed[i] = false;
	}

	m_combo[CB_SPRAY] = -1;
	LoadLists();

	{
		int q = (int)EngFuncs::GetCvarFloat( "room_hires" );

		m_combo[CB_QUALITY] = q >= 2 ? 0 : q == 1 ? 1 : 2;
		m_comboChanged[CB_QUALITY] = false;
	}

	for( int i = 0; i < CB_ASPECT; i++ )
	{
		if( i == CB_SPRAY ) { m_comboChanged[i] = false; continue; }

		const char *v = EngFuncs::GetCvarString( kCombos[i].cvar );

		m_combo[i] = -1;
		m_comboChanged[i] = false;
		for( int k = 0; k < kCombos[i].count; k++ )
			if( !stricmp( v, kCombos[i].value[k] )) m_combo[i] = k;
	}

	Q_strncpy( m_oldName, EngFuncs::GetCvarString( "name" ), sizeof( m_oldName ));
	m_name.SetBuffer( m_oldName );
	m_pass.SetBuffer( "" );
}

// only write what the person touched, so untouched values are never rounded or clamped
void CCsdOptions::ApplyOpts( int tab )
{
	for( int i = 0; i < OPT_COUNT; i++ )
	{
		if( !m_changed[i] || ( tab >= 0 && kOpts[i].tab != tab ))
			continue;

		float v = m_value[i];

		if( kOpts[i].type == OPT_INVERT )
		{
			float pitch = fabs( EngFuncs::GetCvarFloat( kOpts[i].cvar ));
			if( pitch == 0 ) pitch = 0.022f;
			v = v ? -pitch : pitch;
		}

		if( kOpts[i].type == OPT_WINDOW )
			EngFuncs::CvarSetValue( kOpts[i].cvar, v ? 0 : 1 );
		else if( kOpts[i].type == OPT_CONSOLE )
		{
			if( v ) EngFuncs::ClientCmd( false, "ui_allowconsole\n" );
		}
		else if( kOpts[i].type == OPT_KBUTTON )
		{
			const char *name = kOpts[i].cvar + 3; // "mlook" / "jlook"
			EngFuncs::ClientCmdF( false, "%c%s\nbind _force_write\n", v ? '+' : '-', name );
		}
		else
		{
			EngFuncs::CvarSetValue( kOpts[i].cvar, v );
			// the add-ons folder is mounted by a filesystem rescan
			if( !strcmp( kOpts[i].cvar, "fs_mount_addon" ))
				EngFuncs::ClientCmd( false, "fs_rescan\n" );
		}
		m_changed[i] = false;
	}
}

void CCsdOptions::Apply()
{
	ApplyOpts( -1 );

	for( int i = 0; i < CB_SPRAY; i++ )
	{
		if( m_comboChanged[i] && m_combo[i] >= 0 )
			EngFuncs::CvarSetString( kCombos[i].cvar, kCombos[i].value[m_combo[i]] );
		m_comboChanged[i] = false;
	}

	if( m_comboChanged[CB_SPRAY] || m_comboChanged[CB_SPRAYCOLOR] )
		WriteSpray();

	if( m_comboChanged[CB_RES] && m_combo[CB_RES] >= 0 )
	{
		int mode = resMode[m_combo[CB_RES]];
		EngFuncs::ClientCmdF( true, "vid_setmode %i\n", mode );
		EngFuncs::CvarSetValue( "vid_mode", mode );
	}
	if( m_comboChanged[CB_QUALITY] && m_combo[CB_QUALITY] >= 0 )
		EngFuncs::CvarSetString( "room_hires", kQualityValue[m_combo[CB_QUALITY]] );
	m_comboChanged[CB_QUALITY] = false;
	m_comboChanged[CB_SPRAY] = m_comboChanged[CB_SPRAYCOLOR] = false;
	m_comboChanged[CB_ASPECT] = m_comboChanged[CB_RES] = false;

	if( strcmp( m_name.GetBuffer(), m_oldName ) && m_name.GetBuffer()[0] )
	{
		EngFuncs::CvarSetString( "name", m_name.GetBuffer( ));
		Q_strncpy( m_oldName, m_name.GetBuffer(), sizeof( m_oldName ));
	}

	// the admin password is a setinfo key, so it is never shown back
	if( m_pass.GetBuffer()[0] )
	{
		char text[64];
		Clean( text, m_pass.GetBuffer(), sizeof( text ));
		EngFuncs::ClientCmdF( false, "setinfo _pw \"%s\"\n", text );
		m_pass.SetBuffer( "" );
	}

	if( m_keysChanged )
	{
		EngFuncs::ClientCmd( false, "host_writeconfig\n" );
		SaveKeys();
	}
}

// remember every binding so Cancel can put them back
void CCsdOptions::SaveKeys()
{
	for( int i = 0; i < 256; i++ )
	{
		const char *b = EngFuncs::KEY_GetBinding( i );
		Q_strncpy( m_binds[i], b ? b : "", sizeof( m_binds[i] ));
	}
	m_keysChanged = false;
}

void CCsdOptions::Cancel()
{
	if( m_keysChanged )
	{
		for( int i = 0; i < 256; i++ )
		{
			const char *b = EngFuncs::KEY_GetBinding( i );
			if( strcmp( b ? b : "", m_binds[i] ))
				EngFuncs::KEY_SetBinding( i, m_binds[i] );
		}
		m_keysChanged = false;
	}
	Hide();
}

void CCsdOptions::OpenPopup( int popup )
{
	m_popup = popup;
	memcpy( m_popValue, m_value, sizeof( m_value ));
	memcpy( m_popChanged, m_changed, sizeof( m_changed ));
	m_name.SetVisibility( false );
	m_pass.SetVisibility( false );
}

void CCsdOptions::ClosePopup( bool keep )
{
	if( keep )
		ApplyOpts( m_popup );
	else
	{
		memcpy( m_value, m_popValue, sizeof( m_value ));
		memcpy( m_changed, m_popChanged, sizeof( m_changed ));
	}
	m_popup = 0;
	m_slide = -1;
	m_name.SetVisibility( m_tab == TAB_MULTI );
	m_pass.SetVisibility( m_tab == TAB_MULTI );
}

void CCsdOptions::LoadLists()
{
	int num = 0, n = 0;
	char **files = EngFuncs::GetFilesList( "logos/*.*", &num, false );
	const char *cur = EngFuncs::GetCvarString( "cl_logofile" );

	for( int i = 0; i < num && n < MAX_LIST; i++ )
	{
		const char *ext = strrchr( files[i], '.' );
		if( !ext || ( stricmp( ext, ".bmp" ) && stricmp( ext, ".png" )))
			continue;

		const char *base = strrchr( files[i], '/' );
		base = base ? base + 1 : files[i];

		Q_strncpy( sprayName[n], base, sizeof( sprayName[n] ));
		char *dot = strrchr( sprayName[n], '.' );
		if( dot ) *dot = 0;
		if( !stricmp( sprayName[n], "remapped" ))
			continue;

		sprayPng[n] = !stricmp( ext, ".png" );
		sprayList[n] = sprayName[n];
		n++;
	}
	kCombos[CB_SPRAY].count = n;
	m_spray = 0;

	// preselect the current spray and its colour
	for( int i = 0; i < n; i++ )
		if( !stricmp( cur, sprayName[i] )) m_combo[CB_SPRAY] = i;

	int mode = (int)EngFuncs::GetCvarFloat( "vid_mode" );
	int aspect = AspectOf( EngFuncs::GetModeString( mode ));

	m_combo[CB_ASPECT] = aspect;
	m_comboChanged[CB_ASPECT] = m_comboChanged[CB_RES] = false;
	FilterModes( aspect );
	for( int i = 0; i < kCombos[CB_RES].count; i++ )
		if( resMode[i] == mode ) m_combo[CB_RES] = i;
}

void CCsdOptions::FilterModes( int aspect )
{
	int n = 0;

	for( int i = 0; n < MAX_LIST; i++ )
	{
		const char *mode = EngFuncs::GetModeString( i );
		if( !mode )
			break;
		if( AspectOf( mode ) != aspect )
			continue;

		Q_strncpy( resName[n], mode, sizeof( resName[n] ));
		resList[n] = resName[n];
		resMode[n] = i;
		n++;
	}
	kCombos[CB_RES].count = n;
	m_combo[CB_RES] = -1;
}

void CCsdOptions::Pick( int combo, int row )
{
	m_combo[combo] = row;
	m_comboChanged[combo] = true;

	if( combo == CB_ASPECT )
		FilterModes( row );
	if( combo == CB_SPRAY )
		m_spray = 0; // reload the preview
}

// same files and cvars as the stock Player Setup page
void CCsdOptions::WriteSpray()
{
	int pos = m_combo[CB_SPRAY];

	if( m_comboChanged[CB_SPRAYCOLOR] && m_combo[CB_SPRAYCOLOR] >= 0 )
		EngFuncs::CvarSetString( "cl_logocolor", kSprayColorValue[m_combo[CB_SPRAYCOLOR]] );

	if( pos < 0 )
		return;

	char filename[128];
	snprintf( filename, sizeof( filename ), "logos/%s.%s", sprayName[pos], sprayPng[pos] ? "png" : "bmp" );

	if( sprayPng[pos] )
	{
		int len = 0;
		void *data = EngFuncs::COM_LoadFile( filename, &len );
		if( !data )
			return;

		EngFuncs::DeleteFile( "logos/remapped.bmp" );
		EngFuncs::COM_SaveFile( "logos/remapped.png", data, len );
		EngFuncs::COM_FreeFile( data );
		EngFuncs::CvarSetString( "cl_logoext", "png" );
	}
	else
	{
		CBMP *bmp = CBMP::LoadFile( filename );
		if( !bmp )
			return;

		int r, g, b;
		if( sscanf( EngFuncs::GetCvarString( "cl_logocolor" ), "%d %d %d", &r, &g, &b ) == 3 )
		{
			byte rgb[3] = { (byte)r, (byte)g, (byte)b };
			bmp->RemapLogo( 1, rgb );
		}
		EngFuncs::DeleteFile( "logos/remapped.png" );
		bmp->Save( "logos/remapped.bmp" );
		EngFuncs::CvarSetString( "cl_logoext", "bmp" );
		delete bmp;
	}

	EngFuncs::CvarSetString( "cl_logofile", sprayName[pos] );
	EngFuncs::CvarSetValue( "@cl_logoupdate", !EngFuncs::GetCvarFloat( "@cl_logoupdate" ));
}

void CCsdOptions::DrawSpray()
{
	int x = PAGE_X + 40, y = PAGE_Y + 120, pos = m_combo[CB_SPRAY];

	Panel( x, y, 64, 64, true, STEAM_BG_DARK );
	if( pos < 0 )
	{
		Text( x, y, 64, 64, "No spray", STEAM_TEXT_DIS, QM_CENTER );
		return;
	}

	if( !m_spray )
	{
		char filename[128];
		snprintf( filename, sizeof( filename ), "logos/%s.%s", sprayName[pos], sprayPng[pos] ? "png" : "bmp" );
		m_spray = EngFuncs::PIC_Load( filename, 0 );
	}
	if( !m_spray )
		return;

	int r = 255, g = 255, b = 255;
	if( !sprayPng[pos] )
	{
		if( m_combo[CB_SPRAYCOLOR] >= 0 )
			sscanf( kSprayColorValue[m_combo[CB_SPRAYCOLOR]], "%d %d %d", &r, &g, &b );
		else sscanf( EngFuncs::GetCvarString( "cl_logocolor" ), "%d %d %d", &r, &g, &b );
	}
	EngFuncs::PIC_Set( m_spray, r, g, b );
	EngFuncs::PIC_DrawTrans( X( x + 2 ), Y( y + 2 ), W( 60 ), H( 60 ));
}

void CCsdOptions::UnbindKey( const char *command )
{
	for( int i = 0; ; i++ )
	{
		const char *str = EngFuncs::KeynumToString( i );

		if( !strcmp( str, "<OUT OF RANGE>" ))
			break;

		const char *b = EngFuncs::KEY_GetBinding( i );
		if( b && !stricmp( b, command ))
			EngFuncs::KEY_SetBinding( i, "" );
	}
}

const char *CCsdOptions::SelectedBind()
{
	if( !m_keys.IsLineUsable( m_keySel ))
		return NULL;
	return m_keys.entries[m_keySel].bind;
}

void CCsdOptions::StartGrab( bool fromClick )
{
	const char *bind = SelectedBind();
	if( !bind )
		return;

	// two keys already: start over with one, like the stock page
	int keys[2];
	CMenuKbActListModel::LookupBoundKeys( bind, keys );
	if( keys[1] != -1 )
		UnbindKey( bind );

	m_grab = true;
	m_grabIgnore = fromClick; // the release of the click that got us here
}

// same file and order as the stock Controls page
void CCsdOptions::ResetKeys()
{
	char *afile = (char *)EngFuncs::COM_LoadFile( "gfx/shell/kb_def.lst", NULL );
	char *pfile = afile;
	char token[1024];

	if( !afile )
		return;

	EngFuncs::ClientCmd( true, "unbindall\n" );

	while(( pfile = EngFuncs::COM_ParseFile( pfile, token, sizeof( token ))) != NULL )
	{
		char key[32], cmd[4096];

		Q_strncpy( key, token, sizeof( key ));
		pfile = EngFuncs::COM_ParseFile( pfile, token, sizeof( token ));
		if( !pfile ) break;

		if( key[0] == '\\' && key[1] == '\\' )
		{
			key[0] = '\\';
			key[1] = '\0';
		}

		snprintf( cmd, sizeof( cmd ), "bind \"%s\" \"%s\"\n", key, token );
		EngFuncs::ClientCmd( true, cmd );
	}

	EngFuncs::COM_FreeFile( afile );
	m_keys.Update();
	m_keysChanged = true;
}

void CCsdOptions::Show()
{
	CMenuBaseWindow::Show();
	Load();
	SaveKeys();
	m_popup = 0;
	m_keys.Update();
	m_slide = -1;
	m_openCombo = -1;
	m_grab = m_keyDown = m_dragging = m_listDown = false;
	m_name.SetVisibility( m_tab == TAB_MULTI );
	m_pass.SetVisibility( m_tab == TAB_MULTI );
}

void CCsdOptions::Draw()
{
	if( m_dragging )
	{
		int dx = (int)(( uiStatic.cursorX - m_dragX ) / uiStatic.scaleX );
		int dy = (int)(( uiStatic.cursorY - m_dragY ) / uiStatic.scaleY );

		if( dx || dy )
		{
			int homeX = ( uiStatic.width - DLG_W * 3 / 2 ) / 2, homeY = ( 768 - DLG_H * 3 / 2 ) / 2;
			int newX = bound( -homeX, m_offX + dx, homeX );
			int newY = bound( -homeY, m_offY + dy, homeY );

			pos.x += newX - m_offX;
			pos.y += newY - m_offY;
			m_offX = newX;
			m_offY = newY;
			m_dragX = uiStatic.cursorX;
			m_dragY = uiStatic.cursorY;
			CalcPosition();
			CalcItemsPositions();
		}
	}

	if( m_slide >= 0 )
	{
		const Opt &o = kOpts[m_slide];
		float f = (float)( uiStatic.cursorX - X( PAGE_X + o.x )) / W( o.w );

		m_value[m_slide] = o.lo + bound( 0.0f, f, 1.0f ) * ( o.hi - o.lo );
		m_changed[m_slide] = true;
	}

	Panel( 0, 0, DLG_W, DLG_H, false, STEAM_BG );
	Text( 10, 0, 200, 26, "Options", STEAM_TEXT );
	Button( DLG_W - 26, 4, 20, 20, "X" );

	Panel( PAGE_X, PAGE_Y, DLG_W - 16, BOTTOM_Y - PAGE_Y - 8, false, STEAM_BG );
	for( int i = 0; i < TAB_COUNT; i++ )
	{
		int x = PAGE_X + i * TAB_W, top = i == m_tab ? 28 : 31;

		Panel( x, top, TAB_W, PAGE_Y + 1 - top, false, STEAM_BG );
		if( i == m_tab )
			UI_FillRect( X( x + 2 ), Y( PAGE_Y - 2 ), W( TAB_W - 4 ), H( 5 ), STEAM_BG );
		Text( x, top, TAB_W, PAGE_Y - top, kTabs[i], i == m_tab ? 0xFFFFFFFF : STEAM_TEXT, QM_CENTER );
	}

	for( int i = 0; i < LABEL_COUNT; i++ )
	{
		if( kLabels[i].tab == m_tab )
			Text( PAGE_X + kLabels[i].x, PAGE_Y + kLabels[i].y, 260, 24, kLabels[i].text, STEAM_TEXT );
	}

	DrawOpts( m_tab );

	for( int i = 0; i < COMBO_COUNT; i++ )
	{
		const Combo &c = kCombos[i];

		if( c.tab != m_tab )
			continue;

		int x = PAGE_X + c.x, y = PAGE_Y + c.y;
		Panel( x, y, c.w, COMBO_H, true, STEAM_BG_DARK );
		Text( x + 6, y, c.w - 24, COMBO_H, m_combo[i] >= 0 ? c.text[m_combo[i]] : ( c.count ? "Select..." : "None found" ), STEAM_TEXT );
		Panel( x + c.w - 20, y + 2, 18, COMBO_H - 4, false, STEAM_BG );
		Text( x + c.w - 20, y, 18, COMBO_H, "v", STEAM_TEXT, QM_CENTER );
	}

	if( m_tab == TAB_MULTI )
	{
		// crosshair preview: same colour, size and translucency as in game
		int r = 50, g = 250, b = 50, arm = 10;
		int cx = PAGE_X + 283 + 32, cy = PAGE_Y + 118 + 32;

		if( m_combo[1] >= 0 )
			sscanf( kXhairColorValue[m_combo[1]], "%d %d %d", &r, &g, &b );
		else sscanf( EngFuncs::GetCvarString( "cl_crosshair_color" ), "%d %d %d", &r, &g, &b );
		if( m_combo[0] == 1 ) arm = 6;
		else if( m_combo[0] == 3 ) arm = 15;

		unsigned int col = ( Value( "cl_crosshair_translucent" ) ? 0xA0000000 : 0xFF000000 ) | ( r << 16 ) | ( g << 8 ) | b;

		Panel( PAGE_X + 283, PAGE_Y + 118, 64, 64, true, STEAM_BG_DARK );
		UI_FillRect( X( cx - 1 ), Y( cy - 3 - arm ), W( 2 ), H( arm ), col );
		UI_FillRect( X( cx - 1 ), Y( cy + 3 ), W( 2 ), H( arm ), col );
		UI_FillRect( X( cx - 3 - arm ), Y( cy - 1 ), W( arm ), H( 2 ), col );
		UI_FillRect( X( cx + 3 ), Y( cy - 1 ), W( arm ), H( 2 ), col );
	}

	if( m_tab == TAB_MULTI )
		DrawSpray();

	if( m_tab == TAB_KEYBOARD )
		DrawKeyboard();

	for( int i = 0; i < LINK_COUNT; i++ )
	{
		if( kLinks[i].tab == m_tab )
			Button( PAGE_X + kLinks[i].x, PAGE_Y + kLinks[i].y, kLinks[i].w, BTN_H, kLinks[i].label );
	}

	Button( OK_X, BOTTOM_Y, BTN_W, BTN_H, "OK" );
	Button( CANCEL_X, BOTTOM_Y, BTN_W, BTN_H, "Cancel" );
	Button( APPLY_X, BOTTOM_Y, BTN_W, BTN_H, "Apply" );

	CMenuBaseWindow::Draw(); // text fields

	// the open list goes over everything else
	if( m_openCombo >= 0 )
	{
		const Combo &c = kCombos[m_openCombo];
		int rows = ComboRows( c ), x = PAGE_X + c.x, y = ListY( c );

		if( m_listDown && H( COMBO_ROW ) > 0 ) // drag to scroll
			m_listTop = m_listTopStart + ( m_listDownY - uiStatic.cursorY ) / H( COMBO_ROW );
		m_listTop = bound( 0, m_listTop, c.count - rows );

		Panel( x, y, c.w, rows * COMBO_ROW + 4, false, STEAM_BG_DARK );
		for( int k = 0; k < rows; k++ )
		{
			int idx = m_listTop + k, ry = y + 2 + k * COMBO_ROW;

			if( Over( x, ry, c.w, COMBO_ROW ) || idx == m_combo[m_openCombo] )
				UI_FillRect( X( x + 2 ), Y( ry ), W( c.w - 4 ), H( COMBO_ROW ), STEAM_BG_LIGHT );
			Text( x + 6, ry, c.w - 14, COMBO_ROW, c.text[idx], STEAM_TEXT );
		}
		if( c.count > rows )
		{
			int h = rows * COMBO_ROW, thumb = h * rows / c.count;
			UI_FillRect( X( x + c.w - 7 ), Y( y + 2 + ( h - thumb ) * m_listTop / ( c.count - rows )), W( 4 ), H( thumb ), STEAM_BORDER_LT );
		}
	}

	if( m_popup )
	{
		Panel( POP_X, POP_Y, POP_W, POP_H, false, STEAM_BG );
		Text( POP_X + 10, POP_Y + 2, 300, 24, m_popup == POP_VIDEO ? "Advanced video settings" :
			m_popup == POP_KEYS ? "Advanced keyboard options" : "Advanced options", STEAM_TEXT );
		DrawOpts( m_popup );
		Button( POP_OK, POP_BTN_Y, 80, BTN_H, "OK" );
		Button( POP_CANCEL, POP_BTN_Y, 80, BTN_H, "Cancel" );
	}

	if( m_grab )
	{
		Panel( 156, 150, 200, 78, false, STEAM_BG );
		Text( 156, 158, 200, 24, "Press a key or button", STEAM_TEXT, QM_CENTER );
		Text( 156, 180, 200, 20, "Esc cancels", STEAM_TEXT_DIS, QM_CENTER );
		Button( 206, 200, 100, 22, "Cancel" );
	}
}

void CCsdOptions::DrawOpts( int tab )
{
	for( int i = 0; i < OPT_COUNT; i++ )
	{
		const Opt &o = kOpts[i];

		if( o.tab != tab )
			continue;

		int x = PAGE_X + o.x, y = PAGE_Y + o.y;

		if( o.type == OPT_SLIDER )
		{
			float f = bound( 0.0f, ( m_value[i] - o.lo ) / ( o.hi - o.lo ), 1.0f );

			Text( x, y - 22, o.w, 20, o.label, STEAM_TEXT );
			Panel( x, y + 10, o.w, 5, true, STEAM_BG_DARK );
			for( int k = 0; k <= 10; k++ )
				UI_FillRect( X( x + ( o.w - 1 ) * k / 10 ), Y( y + 24 ), W( 1 ), H( 5 ), STEAM_BORDER_LT );
			Panel( x + (int)( f * ( o.w - 10 )), y + 2, 10, 20, false, STEAM_BG );

			if( o.num )
			{
				char text[16];
				snprintf( text, sizeof( text ), "%.2f", m_value[i] );
				Panel( x + o.w + 8, y, 48, 22, true, STEAM_BG_DARK );
				Text( x + o.w + 14, y, 40, 22, text, STEAM_TEXT );
			}
		}
		else
		{
			Panel( x, y + 5, 15, 15, true, STEAM_BG_DARK );
			if( m_value[i] )
			{
				// stepped tick
				for( int k = 0; k < 4; k++ )
					UI_FillRect( X( x + 3 + k ), Y( y + 10 + k ), W( 2 ), H( 3 ), STEAM_TEXT_SEL );
				for( int k = 0; k < 6; k++ )
					UI_FillRect( X( x + 6 + k ), Y( y + 12 - k ), W( 2 ), H( 3 ), STEAM_TEXT_SEL );
			}
			Text( x + 23, y, o.w, 24, o.label, o.type == OPT_OFF ? STEAM_TEXT_DIS : STEAM_TEXT );
		}
	}
}

void CCsdOptions::DrawKeyboard()
{
	int n = m_keys.GetRows(), maxTop = n > KEY_ROWS ? n - KEY_ROWS : 0;

	if( m_keyDown ) // drag to scroll
	{
		int moved = ( m_keyDownY - uiStatic.cursorY ) / ( H( KEY_ROW ) > 0 ? H( KEY_ROW ) : 1 );
		m_keyTop = bound( 0, m_keyTopStart + moved, maxTop );
	}
	m_keyTop = bound( 0, m_keyTop, maxTop );

	Text( KEY_X + 6, PAGE_Y + 8, 230, 22, "Action", STEAM_TEXT_SEL );
	Text( KEY_X + 250, PAGE_Y + 8, 110, 22, "Key/Button", STEAM_TEXT_SEL );
	Text( KEY_X + 360, PAGE_Y + 8, 110, 22, "Alternate", STEAM_TEXT_SEL );
	Panel( KEY_X, KEY_Y, KEY_W, KEY_ROWS * KEY_ROW + 4, true, STEAM_BG_DARK );

	for( int row = 0; row < KEY_ROWS && m_keyTop + row < n; row++ )
	{
		int idx = m_keyTop + row, y = KEY_Y + 2 + row * KEY_ROW;
		const CMenuKbActListModel::entry_t &e = m_keys.entries[idx];
		char text[96];

		if( idx == m_keySel )
			UI_FillRect( X( KEY_X + 2 ), Y( y ), W( KEY_W - 14 ), H( KEY_ROW ), STEAM_BG_LIGHT );

		Plain( text, e.display, sizeof( text ));
		if( e.bind[0] )
		{
			Text( KEY_X + 6, y, 240, KEY_ROW, text, STEAM_TEXT );
			Plain( text, e.first, sizeof( text ));
			Text( KEY_X + 250, y, 110, KEY_ROW, text, STEAM_TEXT );
			Plain( text, e.second, sizeof( text ));
			Text( KEY_X + 360, y, 100, KEY_ROW, text, STEAM_TEXT );
		}
		else Text( KEY_X + 6, y, 440, KEY_ROW, text, STEAM_TEXT_SEL ); // section title
	}

	if( n > KEY_ROWS ) // scroll thumb
	{
		int h = KEY_ROWS * KEY_ROW, thumb = h * KEY_ROWS / n;
		UI_FillRect( X( KEY_X + KEY_W - 10 ), Y( KEY_Y + 2 + ( h - thumb ) * m_keyTop / maxTop ), W( 6 ), H( thumb ), STEAM_BORDER_LT );
	}

	Button( KEY_X, KEY_BTN_Y, 70, BTN_H, "Edit" );
	Button( KEY_X + 78, KEY_BTN_Y, 70, BTN_H, "Clear" );
	Button( KEY_X + 156, KEY_BTN_Y, 116, BTN_H, "Use Defaults" );
	Button( KEY_X + 280, KEY_BTN_Y, 116, BTN_H, "Advanced..." );
}

bool CCsdOptions::ClickOpts( int tab )
{
	for( int i = 0; i < OPT_COUNT; i++ )
	{
		const Opt &o = kOpts[i];

		if( o.tab != tab || o.type == OPT_OFF )
			continue;

		if( o.type == OPT_SLIDER )
		{
			if( Over( PAGE_X + o.x, PAGE_Y + o.y, o.w, 30 ))
			{
				m_slide = i;
				return true;
			}
		}
		else if( Over( PAGE_X + o.x, PAGE_Y + o.y, o.w, 22 ))
		{
			// the engine has no way to switch the console off again
			if( o.type == OPT_CONSOLE && m_value[i] && !m_changed[i] )
				return true;
			m_value[i] = !m_value[i];
			m_changed[i] = true;
			return true;
		}
	}

	return false;
}

bool CCsdOptions::KeyDown( int key )
{
	if( m_grab )
	{
		// the next key or button is the new binding (see KeyUp)
		if( UI::Key::IsLeftMouse( key ) && Over( 206, 200, 100, 22 ))
			m_grab = false;
		return true;
	}

	if( m_popup )
	{
		if( UI::Key::IsEscape( key ))
			ClosePopup( false );
		else if( UI::Key::IsLeftMouse( key ))
		{
			if( Over( POP_OK, POP_BTN_Y, 80, BTN_H ))
				ClosePopup( true );
			else if( Over( POP_CANCEL, POP_BTN_Y, 80, BTN_H ))
				ClosePopup( false );
			else ClickOpts( m_popup );
		}
		return true;
	}

	if( UI::Key::IsEscape( key ) && m_openCombo < 0 )
	{
		Cancel();
		return true;
	}

	if( m_openCombo >= 0 )
	{
		const Combo &c = kCombos[m_openCombo];

		if( UI::Key::IsLeftMouse( key ))
		{
			// picked on release, so the list can be dragged
			if( Over( PAGE_X + c.x, ListY( c ), c.w, ComboRows( c ) * COMBO_ROW + 4 ))
			{
				m_listDown = true;
				m_listDownY = uiStatic.cursorY;
				m_listTopStart = m_listTop;
			}
			else m_openCombo = -1;
		}
		else if( key == K_MWHEELUP ) m_listTop--;
		else if( key == K_MWHEELDOWN ) m_listTop++;
		else if( UI::Key::IsEscape( key )) m_openCombo = -1;
		return true;
	}

	if( m_tab == TAB_KEYBOARD && ( key == K_MWHEELUP || key == K_MWHEELDOWN ))
	{
		m_keyTop += key == K_MWHEELUP ? -3 : 3; // clamped when drawn
		return true;
	}

	if( !UI::Key::IsLeftMouse( key ))
		return CMenuBaseWindow::KeyDown( key );

	if( Over( DLG_W - 26, 4, 20, 20 ) || Over( CANCEL_X, BOTTOM_Y, BTN_W, BTN_H ))
	{
		Cancel();
		return true;
	}
	if( Over( OK_X, BOTTOM_Y, BTN_W, BTN_H ))
	{
		Apply();
		Hide();
		return true;
	}
	if( Over( APPLY_X, BOTTOM_Y, BTN_W, BTN_H ))
	{
		Apply();
		return true;
	}

	if( Over( 0, 0, DLG_W, 26 ))
	{
		m_dragging = true;
		m_dragX = uiStatic.cursorX;
		m_dragY = uiStatic.cursorY;
		return true;
	}

	for( int i = 0; i < TAB_COUNT; i++ )
	{
		if( Over( PAGE_X + i * TAB_W, 28, TAB_W, PAGE_Y - 28 ))
		{
			m_tab = i;
			m_openCombo = -1;
			m_name.SetVisibility( m_tab == TAB_MULTI );
			m_pass.SetVisibility( m_tab == TAB_MULTI );
			return true;
		}
	}

	for( int i = 0; i < COMBO_COUNT; i++ )
	{
		if( kCombos[i].tab == m_tab && Over( PAGE_X + kCombos[i].x, PAGE_Y + kCombos[i].y, kCombos[i].w, COMBO_H ))
		{
			if( kCombos[i].count )
			{
				m_openCombo = i;
				m_listTop = m_combo[i] > 0 ? m_combo[i] : 0; // clamped when drawn
				m_listDown = false;
			}
			return true;
		}
	}

	if( m_tab == TAB_KEYBOARD )
	{
		if( Over( KEY_X, KEY_Y, KEY_W, KEY_ROWS * KEY_ROW + 4 ))
		{
			m_keyDown = true;
			m_keyDownY = uiStatic.cursorY;
			m_keyTopStart = m_keyTop;
			return true;
		}
		if( Over( KEY_X, KEY_BTN_Y, 70, BTN_H ))
		{
			StartGrab( true );
			return true;
		}
		if( Over( KEY_X + 78, KEY_BTN_Y, 70, BTN_H ))
		{
			if( const char *bind = SelectedBind( ))
			{
				UnbindKey( bind );
				m_keys.Update();
				m_keysChanged = true;
			}
			return true;
		}
		if( Over( KEY_X + 156, KEY_BTN_Y, 116, BTN_H ))
		{
			m_confirmKeys.Show();
			return true;
		}
		if( Over( KEY_X + 280, KEY_BTN_Y, 116, BTN_H ))
		{
			OpenPopup( POP_KEYS );
			return true;
		}
	}

	if( ClickOpts( m_tab ))
		return true;

	for( int i = 0; i < LINK_COUNT; i++ )
	{
		if( kLinks[i].tab == m_tab && Over( PAGE_X + kLinks[i].x, PAGE_Y + kLinks[i].y, kLinks[i].w, BTN_H ))
		{
			OpenPopup( kLinks[i].popup );
			return true;
		}
	}

	return CMenuBaseWindow::KeyDown( key );
}

bool CCsdOptions::KeyUp( int key )
{
	if( m_grab )
	{
		// ignore the release of the click on Edit
		if( UI::Key::IsLeftMouse( key ) && m_grabIgnore )
		{
			m_grabIgnore = false;
			return true;
		}

		m_grab = false;

		const char *bind = SelectedBind();
		if( bind && !UI::Key::IsConsole( key ) && key != K_ESCAPE )
		{
			EngFuncs::ClientCmdF( true, "bind \"%s\" \"%s\"\n", EngFuncs::KeynumToString( key ), bind );
			m_keysChanged = true;
		}
		m_keys.Update();
		return true;
	}

	if( m_listDown && UI::Key::IsLeftMouse( key ))
	{
		m_listDown = false;

		int move = uiStatic.cursorY - m_listDownY;
		if( move < 0 ) move = -move;

		if( m_openCombo >= 0 && H( COMBO_ROW ) > 0 && move < H( COMBO_ROW ) / 2 )
		{
			const Combo &c = kCombos[m_openCombo];
			int row = ( uiStatic.cursorY - Y( ListY( c ) + 2 )) / H( COMBO_ROW );

			if( row >= 0 && row < ComboRows( c ))
				Pick( m_openCombo, m_listTop + row );
			m_openCombo = -1;
		}
		return true;
	}

	if( UI::Key::IsLeftMouse( key ))
	{
		m_dragging = false;
		m_slide = -1;

		if( m_keyDown )
		{
			m_keyDown = false;

			// a tap picks a row, a second tap on it edits; a drag only scrolls
			int move = uiStatic.cursorY - m_keyDownY;
			if( move < 0 ) move = -move;

			if( move < H( KEY_ROW ) / 2 && H( KEY_ROW ) > 0 )
			{
				int row = ( uiStatic.cursorY - Y( KEY_Y + 2 )) / H( KEY_ROW );
				int idx = m_keyTop + row;

				if( row >= 0 && row < KEY_ROWS && m_keys.IsLineUsable( idx ))
				{
					if( idx == m_keySel )
						StartGrab( false );
					else m_keySel = idx;
				}
			}
			return true;
		}
	}

	return CMenuBaseWindow::KeyUp( key );
}
}

ADD_MENU( menu_csd_options, CCsdOptions, UI_CsdOptions_Menu );
