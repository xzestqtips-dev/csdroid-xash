#!/bin/bash
# Chat scroll back. The chat keeps the last 100 messages and you can read them again:
#   chat_scroll_up    older messages (3 lines at a time)
#   chat_scroll_down  newer messages
#   chat_scroll_end   close the history
# The history panel closes by itself 8 seconds after the last scroll. Two touch buttons, shown
# with the chat buttons ("+" older, "-" newer), are added to the default layout. On an existing
# touch layout, type "exec chatscroll.cfg" once in the console to add them.
# Run from the directory holding cs16-client/ and xash3d-fwgs/, after patch.sh.
python3 - <<'PY'
p = "cs16-client/cl_dll/saytext.cpp"
s = open(p).read()
if "csd_chat_history" in s:
    raise SystemExit(0)

def sub(a, b):
    global s
    if s.count(a) != 1:
        raise SystemExit("chat-scroll: anchor not found: %r" % a[:60])
    s = s.replace(a, b, 1)

# ---- history storage, wrapping and drawing ----
sub("static int Y_START = 0;\n", r'''static int Y_START = 0;

// CS-Droid: csd_chat_history - the last messages stay readable, see chat-scroll.sh
#define CSD_HIST		100
#define CSD_HIST_ROWS	8
#define CSD_HIST_SHOW	8.0f
#define CSD_HIST_STEP	3

struct csd_histmsg_t
{
	char text[MAX_CHARS_PER_LINE];
	float color[3];
	bool hasColor;
};

struct csd_histseg_t
{
	short msg, start, len;
	char carry; // colour code in effect where this row starts
};

static csd_histmsg_t g_csdHist[CSD_HIST];
static int g_csdHistTotal;				// messages ever stored
static csd_histseg_t g_csdSegs[CSD_HIST * 6];
static int g_csdSegCount;
static bool g_csdSegDirty = true;
static int g_csdHistOffset;				// rows scrolled up from the newest
static float g_csdHistUntil;

static bool CSD_IsColorCode( char c ) { return c == '\x01' || c == '\x02' || c == '\x03' || c == '\x04'; }

static void CSD_HistAdd( const char *text, const float *color )
{
	csd_histmsg_t &m = g_csdHist[g_csdHistTotal % CSD_HIST];

	strlcpy( m.text, text, sizeof( m.text ));
	m.hasColor = color != NULL;
	if( color )
	{
		m.color[0] = color[0];
		m.color[1] = color[1];
		m.color[2] = color[2];
	}
	g_csdHistTotal++;
	g_csdSegDirty = true;
}

// split every stored message into rows that fit the screen
static void CSD_HistBuild( void )
{
	g_csdSegCount = 0;
	g_csdSegDirty = false;

	const int first = max( 0, g_csdHistTotal - CSD_HIST );
	const int maxw = ScreenWidth - 40 - LINE_START;

	for( int n = first; n < g_csdHistTotal; n++ )
	{
		const char *t = g_csdHist[n % CSD_HIST].text;
		const int len = (int)strlen( t );
		int start = 0, width = 0, lastSpace = -1;
		char carry = '\x01', cur = '\x01';

		for( int i = 0; i <= len; i++ )
		{
			if( i < len && CSD_IsColorCode( t[i] ))
			{
				cur = t[i];
				continue;
			}

			if( i < len )
			{
				char one[2] = { t[i], 0 };
				int cw = 0, ch = 0;

				DrawUtils::ConsoleStringSize( one, &cw, &ch );
				if( t[i] == ' ' )
					lastSpace = i;
				width += cw;
			}

			const bool end = i == len;
			if( ( width > maxw && i > start ) || end )
			{
				int cut = i;

				if( !end && lastSpace > start )
					cut = lastSpace;
				if( g_csdSegCount < (int)( sizeof( g_csdSegs ) / sizeof( g_csdSegs[0] )) && cut > start )
				{
					csd_histseg_t &sg = g_csdSegs[g_csdSegCount++];

					sg.msg = (short)( n % CSD_HIST );
					sg.start = (short)start;
					sg.len = (short)( cut - start );
					sg.carry = carry;
				}
				if( end )
					break;
				start = cut;
				while( start < len && t[start] == ' ' )
					start++;
				i = start - 1;
				width = 0;
				lastSpace = -1;
				carry = cur;
			}
		}
	}
}

static bool CSD_HistShowing( float flTime )
{
	return g_csdHistUntil > flTime;
}

static void CSD_HistDraw( float flTime )
{
	if( !CSD_HistShowing( flTime ))
		return;
	if( g_csdSegDirty )
		CSD_HistBuild();

	int cw = 0, rowh = 0;
	DrawUtils::ConsoleStringSize( "Ag", &cw, &rowh );
	if( rowh <= 0 )
		rowh = 16;

	const int rows = CSD_HIST_ROWS;
	const int pad = 4;
	const int w = ScreenWidth - 20;
	const int h = rows * rowh + pad * 2;
	const int x0 = 10;
	const int y0 = ScreenHeight - 60 - h;

	g_csdHistOffset = bound( 0, g_csdHistOffset, max( 0, g_csdSegCount - rows ));

	gEngfuncs.pfnFillRGBABlend( x0, y0, w, h, 0, 0, 0, 170 );
	gEngfuncs.pfnFillRGBABlend( x0, y0 - rowh - 2, w, rowh + 2, 0, 0, 0, 170 );

	char title[64];
	snprintf( title, sizeof( title ), "Chat history %d/%d", min( g_csdSegCount, g_csdSegCount - g_csdHistOffset ), g_csdSegCount );
	DrawUtils::SetConsoleTextColor( g_ColorGreen[0], g_ColorGreen[1], g_ColorGreen[2] );
	DrawUtils::DrawConsoleString( x0 + pad, y0 - rowh - 1, title );

	const int last = g_csdSegCount - g_csdHistOffset; // one past the newest visible row
	int y = y0 + pad;

	for( int r = max( 0, last - rows ); r < last; r++, y += rowh )
	{
		const csd_histseg_t &sg = g_csdSegs[r];
		const csd_histmsg_t &m = g_csdHist[sg.msg];
		char buf[256];
		int bp = 0, x = x0 + pad;
		char code = sg.carry;

		#define CSD_SETCOLOR( c ) do { \
			if( (c) == '\x03' && m.hasColor ) DrawUtils::SetConsoleTextColor( m.color[0], m.color[1], m.color[2] ); \
			else if( (c) == '\x04' ) DrawUtils::SetConsoleTextColor( g_ColorGreen[0], g_ColorGreen[1], g_ColorGreen[2] ); \
			else DrawUtils::SetConsoleTextColor( g_ColorYellow[0], g_ColorYellow[1], g_ColorYellow[2] ); } while( 0 )

		CSD_SETCOLOR( code );

		for( int i = sg.start; i < sg.start + sg.len; i++ )
		{
			const char c = m.text[i];

			if( CSD_IsColorCode( c ))
			{
				if( bp )
				{
					buf[bp] = 0;
					x = DrawUtils::DrawConsoleString( x, y, buf );
					bp = 0;
				}
				code = c;
				CSD_SETCOLOR( code );
			}
			else if( bp < (int)sizeof( buf ) - 1 )
				buf[bp++] = c;
		}

		if( bp )
		{
			buf[bp] = 0;
			DrawUtils::DrawConsoleString( x, y, buf );
		}

		#undef CSD_SETCOLOR
	}
}

static void CSD_HistShow( int delta )
{
	// scroll the history: delta > 0 goes back to older messages
	if( !CSD_HistShowing( gHUD.m_flTime ))
		g_csdHistOffset = 0;
	if( g_csdSegDirty )
		CSD_HistBuild();

	g_csdHistOffset = bound( 0, g_csdHistOffset + delta, max( 0, g_csdSegCount - CSD_HIST_ROWS ));
	g_csdHistUntil = gHUD.m_flTime + CSD_HIST_SHOW;
	gHUD.m_SayText.m_iFlags |= HUD_DRAW;
}

static void CSD_HistUp( void ) { CSD_HistShow( CSD_HIST_STEP ); }
static void CSD_HistDown( void ) { CSD_HistShow( -CSD_HIST_STEP ); }
static void CSD_HistEnd( void ) { g_csdHistUntil = 0.0f; }
''')

# ---- commands ----
sub("\tm_HUD_saytext_sound = gEngfuncs.pfnRegisterVariable( \"hud_saytext_sound\", \"0\", FCVAR_ARCHIVE );\n",
    "\tm_HUD_saytext_sound = gEngfuncs.pfnRegisterVariable( \"hud_saytext_sound\", \"0\", FCVAR_ARCHIVE );\n\n"
    "\tgEngfuncs.pfnAddCommand( \"chat_scroll_up\", CSD_HistUp );\n"
    "\tgEngfuncs.pfnAddCommand( \"chat_scroll_down\", CSD_HistDown );\n"
    "\tgEngfuncs.pfnAddCommand( \"chat_scroll_end\", CSD_HistEnd );\n")

# ---- keep the messages ----
sub("\t// make sure the text fits in one line\n\tEnsureTextFitsInOneLineAndWrapIfHaveTo( i );\n",
    "\tCSD_HistAdd( g_szLineBuffer[i], g_pflNameColors[i] );\n\n"
    "\t// make sure the text fits in one line\n\tEnsureTextFitsInOneLineAndWrapIfHaveTo( i );\n")

# ---- forget them with the level; hide the live lines while the history is open ----
sub("void CHudSayText :: InitHUDData( void )\n{\n",
    "void CHudSayText :: InitHUDData( void )\n{\n\tg_csdHistTotal = 0;\n\tg_csdSegCount = 0;\n\tg_csdSegDirty = true;\n\tg_csdHistUntil = 0.0f;\n")
sub("\tfor (int i = 0; i < MAX_LINES; i++)\n\t{\n\t\tif (!g_szLineBuffer[i][0]) // skip empty string\n",
    "\tfor (int i = 0; i < MAX_LINES && !CSD_HistShowing( flTime ); i++)\n\t{\n\t\tif (!g_szLineBuffer[i][0]) // skip empty string\n")
sub("\t\t\ty += line_height + ( gp ? (int)gp->value : 0 );\n\t\t}\n\t}\n\t\n\treturn 1;\n}\n",
    "\t\t\ty += line_height + ( gp ? (int)gp->value : 0 );\n\t\t}\n\t}\n\n\tCSD_HistDraw( flTime );\n\n\treturn 1;\n}\n")
open(p, "w").write(s)
print("ok chat history")
PY
[ $? -eq 0 ] || exit 1

# ---- touch buttons: default layout, and a file to add them to an existing layout ----
A=xash3d-fwgs/android/app/src/main/assets
cat > $A/chatscroll.cfg <<'CFG'
// adds the chat history buttons to the current touch layout (type "exec chatscroll.cfg" once)
touch_addbutton "say_up" "touch/gfx/plus" "chat_scroll_up" 0.240000 0.248889 0.300000 0.355556 255 255 255 150 1 1
touch_addbutton "say_down" "touch/gfx/minus" "chat_scroll_down" 0.320000 0.248889 0.380000 0.355556 255 255 255 150 1 1
CFG
if ! grep -q 'touch_addbutton "say_up"' $A/touch.cfg; then
	printf '\ntouch_addbutton "say_up" "touch/gfx/plus" "chat_scroll_up" 0.240000 0.248889 0.300000 0.355556 255 255 255 150 1 1\ntouch_addbutton "say_down" "touch/gfx/minus" "chat_scroll_down" 0.320000 0.248889 0.380000 0.355556 255 255 255 150 1 1\n' >> $A/touch.cfg
fi
