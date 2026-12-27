# Every touch layout save keeps the previous five in touch_backup/.
# touch_restore 1 (newest) .. 5 brings one back.
P = "xash3d-fwgs/engine/client/input/in_touch.c"
s = open(P, errors="surrogateescape").read()

def edit(old, new):
    global s
    if s.count(old) != 1:
        raise SystemExit("touch-backup: anchor not found: %r" % old)
    s = s.replace(old, new, 1)

if "Touch_Backup" not in s:
    edit("void Touch_WriteConfig( void )\n{\n", r'''#define CSD_TOUCH_BACKUPS 5

static void Touch_BackupName( char *out, size_t size, int n )
{
	string base;

	COM_FileBase( touch_config_file.string, base, sizeof( base ));
	Q_snprintf( out, size, "touch_backup/%s_%d.cfg", base, n );
}

static void Touch_CopyFile( const char *from, const char *to )
{
	fs_offset_t len = 0;
	byte *data = FS_LoadFile( from, &len, true );

	if( !data )
		return;
	if( len > 0 )
		FS_WriteFile( to, data, len );
	Mem_Free( data );
}

// shift 1..4 down one, then keep the file that is about to be replaced as 1
static void Touch_Backup( void )
{
	string from, to;
	int i;

	if( !FS_FileExists( touch_config_file.string, true ))
		return;

	for( i = CSD_TOUCH_BACKUPS - 1; i >= 1; i-- )
	{
		Touch_BackupName( from, sizeof( from ), i );
		Touch_BackupName( to, sizeof( to ), i + 1 );
		Touch_CopyFile( from, to );
	}
	Touch_BackupName( to, sizeof( to ), 1 );
	Touch_CopyFile( touch_config_file.string, to );
}

static void Touch_Restore_f( void )
{
	string name;
	int n = Cmd_Argc() > 1 ? Q_atoi( Cmd_Argv( 1 )) : 1;

	Touch_BackupName( name, sizeof( name ), n );
	if( n < 1 || n > CSD_TOUCH_BACKUPS || !FS_FileExists( name, true ))
	{
		Con_Printf( "usage: touch_restore <1-5>  (no backup %d yet)\n", n );
		return;
	}
	Cbuf_AddTextf( "exec \"%s\"\n", name );
	Con_Printf( "restored %s, run touch_writeconfig to keep it\n", name );
}

void Touch_WriteConfig( void )
{
''')
    edit("\tif( Touch_DumpConfig( newconfigfile, touch_config_file.string ))\n\t{\n",
         "\tif( Touch_DumpConfig( newconfigfile, touch_config_file.string ))\n\t{\n\t\tTouch_Backup();\n")
    edit('\tCmd_AddRestrictedCommand( "touch_writeconfig", Touch_WriteConfig, "save current config" );\n',
         '\tCmd_AddRestrictedCommand( "touch_writeconfig", Touch_WriteConfig, "save current config" );\n'
         '\tCmd_AddRestrictedCommand( "touch_restore", Touch_Restore_f, "restore a layout backup" );\n')
    open(P, "w", errors="surrogateescape").write(s)
print("ok touch backup")
