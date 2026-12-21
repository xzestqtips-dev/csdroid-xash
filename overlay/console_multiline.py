# Multi-line commands in the console: every pasted line runs, in order,
# including the last one and lines pasted from the phone keyboard's clipboard.
p = "xash3d-fwgs/engine/client/console.c"
s = open(p).read()

def rep(a, b):
    global s
    assert s.count(a) == 1, a
    s = s.replace(a, b, 1)

if "con_lines_pending" not in s:
    rep("static void Field_CharEvent( field_t *edit, int ch );\n",
        "static void Field_CharEvent( field_t *edit, int ch );\n"
        "static qboolean con_lines_pending; // got a newline this frame, run the last line too\n")

    # Paste button / Ctrl-V
    rep("""				Key_Console( K_ENTER );
		}
		else
		{
			Field_CharEvent( edit, cbd[i] );
		}
	}
""", """				Key_Console( K_ENTER );
			con_lines_pending = true;
		}
		else
		{
			Field_CharEvent( edit, cbd[i] );
		}
	}
""")

    # keyboard clipboard: text arrives as characters, newlines used to be dropped
    rep("void Con_CharEvent( int key )\n{\n",
        "void Con_CharEvent( int key )\n{\n"
        "\tif( cls.key_dest == key_console && key == '\\n' )\n"
        "\t{\n"
        "\t\tif( !COM_StringEmpty( con.input.buffer ))\n"
        "\t\t\tKey_Console( K_ENTER );\n"
        "\t\tcon_lines_pending = true;\n"
        "\t\treturn;\n"
        "\t}\n\n")

    # once all input for this frame is in, run what is left (no trailing newline)
    rep("void Con_RunConsole( void )\n{\n",
        "void Con_RunConsole( void )\n{\n"
        "\tif( con_lines_pending )\n"
        "\t{\n"
        "\t\tcon_lines_pending = false;\n"
        "\t\tif( cls.key_dest == key_console && !COM_StringEmpty( con.input.buffer ))\n"
        "\t\t\tKey_Console( K_ENTER );\n"
        "\t}\n\n")
    open(p, "w").write(s)
print("console multiline ok")
