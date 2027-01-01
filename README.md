# Goldclient Mobile

Counter-Strike 1.6 for Android, built on the Xash3D FWGS engine and the open-source cs16-client.

The project aims to make the game playable on a touch screen without giving up the behaviour of the original. It adds a touch layout editor, arbitrary resolutions, a usable console, and a number of fixes for problems specific to phones.

- Editable touch controls that follow the selected resolution
- Any resolution, scaled to fill the screen, with accurate touch input
- Console with autocomplete, multi-line input and a translucent background
- Bug fixes, quality-of-life settings and reduced battery use
- Updated as issues are found

This is an independent project. It is not affiliated with GoldClient, Valve or the Xash3D FWGS team. Several features were modelled on the changelog published on the GoldClient website and were implemented separately for this build.

## Installation

1. Open the Actions tab of this repository and select the latest successful build.
2. Download the artifact matching your device: `Goldclient-Mobile-arm64-v8a` for most current phones, `Goldclient-Mobile-armeabi-v7a` for older 32-bit devices.
3. Extract the archive and install the APK.
4. Start the application and choose a resolution in the loader. The first start copies the game files and takes a short while.

The package name is `com.goldclient.mobile`. The application installs alongside the official Xash3D app and does not replace it. Settings from other builds are not carried over.

## Changelog

### 🚀 New Features

Display and resolution
- Any resolution can be selected in the loader or under Options > Video > Video Modes. Android scales the image to the full screen, the same way the official Xash3D app does.
- `csd_resscale <scale>` sets the resolution as a fraction of the screen, like the official app's resolution scale: the width and height are the screen size divided by the scale. `csd_resscale 2` is half the screen, `1` is native, and `0.5` is the smallest value. The game restarts to apply it.
- The smallest custom resolution is 320 x 200. Anything smaller is refused.
- The chosen size is passed to the engine as `-width` and `-height`, and is set again if Android changes the size of the picture.
- Touch buttons keep their native size at custom resolutions.
- Menu transitions, button fades and the sliding console are removed.
- Smooth scaling is the default.
- The FPS counter is shown in the top-left corner.

Touch controls
- Gameplay buttons are drawn by a full-screen Android layer at the screen's native size, whatever resolution is chosen.
- Layout editor: tap EDIT at the top centre, drag buttons to move them, and use SMALLER, BIGGER, OPACITY, SHOW/HIDE or RESET. Tap DONE to finish.
- This layout is stored separately from `touch.cfg`. Layouts made in older builds are not imported.
- The touch buttons' look area aims with the CS 1.6 formula: `sensitivity` x 0.022 per count, the screen width counting as 1818 counts, equal horizontally and vertically, with `zoom_sensitivity_ratio` when zoomed. `touch_sensitivity` is an extra multiplier.
- `touch_zoom_sens 1` reduces turning speed while zoomed, using the same scaling as the mouse in CS 1.6.
- The score button shows the scoreboard while held, and movement continues.
- Scoped weapons (AWP, Scout, G3SG1, SG550) change zoom once per tap, and the zoom delay is shortened.

Console
- Command chaining, a translucent background and an autocomplete popup.
- Every line of a multi-line paste is executed in order.
- `config.cfg`, `userconfig.cfg` and `autoexec.cfg` are loaded at startup.
- Unknown-command, read-only and cheat-protection messages from startup configs are hidden until the first frame.
- Xash3D and client version labels are removed from the menu and the console.

Interface and audio
- CS 1.6 fonts (Tahoma, Verdana Bold) in the menus and in game.
- Message of the day and spectator bars matching the Steam client.
- Crosshair options for sniper weapons and very small crosshairs.
- Headshot sound, `cl_headshotsound`, under Options > Advanced. It plays only for your own headshot kills.
- Announcer sounds, `cl_utsounds`, under Options > Advanced: first blood, multikills and killing sprees. Ported from the UTSounds plugin by Lev and works without a server plugin. Disabled by default.
- Steam voice options: microphone boost and muting of other sounds.
- Chat history: the last 100 chat messages can be read again. `chat_scroll_up` goes back 3 lines at a time, `chat_scroll_down` comes forward and `chat_scroll_end` closes it. The panel closes by itself 8 seconds after the last scroll. Two buttons, `+` (older) and `-` (newer), appear with the chat buttons when you tap the chat button. On a touch layout you already have, type `exec chatscroll.cfg` once to add them.
- Kill fade, `cl_killfade 1`: the screen flashes blue for about half a second when you kill someone. `cl_killfade_color "R G B"` sets the colour (default `0 0 180`) and `cl_killfade_alpha` the strength from 0 to 255 (default 75). Ported from the Blue Kill Fade plugin and works without a server plugin. Disabled by default.
- Crosshair opacity, `cl_crosshair_alpha` from 0 to 1, for both the normal and the custom crosshair.

Additions based on the GoldClient changelog
- A speaker icon is shown on the scoreboard next to players who are talking.
- Weapon field of view slider, `viewmodel_fov`, under Options > Advanced.
- `viewmodel_retract` moves the weapon back when close to a wall.
- `cl_bobamt_vert` and `cl_bobamt_lat` set the strength of classic weapon bob.
- CS:GO and CS2 weapon bob, `cl_csgo_bob 1` (CS:GO) or `cl_csgo_bob 2` (CS2). The screen no longer bobs. CS:GO follows the Source engine bob: the bob builds up over about a second after you start moving and fades out when you stop or jump, with a figure-eight sway and the weapon pulled in and down while you run. It uses CS:GO's default values: `cl_csgo_bobcycle` 0.98, `cl_csgo_bobup` 0.5, `cl_csgo_bobamt_vert` 0.14, `cl_csgo_bobamt_lat` 0.33 and `cl_csgo_bob_lower` 21. `cl_csgo_bob_scale` (default 2.5) makes the whole CS:GO bob stronger or weaker. CS2 is smoother and calmer: gentle sine sway, an eased run pose and a little idle breathing, scaled by `cl_cs2_bob_scale` (default 1). Disabled by default.
- Weapon sway, `cl_weaponsway 1`: the weapon drifts the other way and tilts when you turn, then settles. `cl_weaponsway_amount` sets the strength, and a negative value flips the direction. Weapon lag, `cl_weaponlag`, is now on by default. Sway and lag work with both the classic bob and the CS:GO bob.
- `hud_radar_mapscale_dynamic` and `hud_radar_mapscale_dynamic_min` scale the radar to fit all visible teammates and objectives.
- `hud_saytext_gap` sets the spacing of chat lines.
- `hud_draw_only_deathnotices` hides the HUD except for the kill feed.
- `cl_legs 1` draws the player's own body when looking down. `cl_legs_back` and `cl_legs_up` adjust where the body sits.
- Options > Advanced > View settings: sliders for the weapon position (`viewmodel_offset_x`, `viewmodel_offset_y`, `viewmodel_offset_z`, each from -5 to 5, with a reset button) and switches for weapon sway, view bob, and health and money on the scoreboard.

Radar settings
- `hud_radar_x`, `hud_radar_y`: position offset
- `hud_radar_color`, `hud_radar_alpha`: background tint and brightness
- `hud_radar_teamcolor`: colour of teammate markers
- `hud_radar_dotsize`: marker size
- `hud_radar_location`: show or hide the location text

Application
- Separate package name, `com.goldclient.mobile`, and the CS 1.6 icon.
- `fps_max` works as intended. Brightness, music volume and other defaults follow CS 1.6.

### 🐛 Bug Fixes

- Settings, key binds and sensitivity are saved when the app moves to the background. Previously they were lost when Android ended the process.
- Touch input is correct when the image is scaled. Touches were previously interpreted at the wrong size.
- The back gesture opens the pause menu again. Only the buttons next to the side edges block it, so swipe from an empty part of an edge.
- `touch.cfg` is stored in native terms, so a layout created at a custom resolution does not affect later native launches.
- The game surface fills the screen instead of appearing in the top-left corner.
- Menu 3D previews no longer erase the menu at custom resolutions.
- The class menu and `default_fov` work at custom resolutions.
- Decals no longer flicker on walls.
- M4A1 reload animation: the client starts it when the server reports the reload, and no longer replaces a predicted reload animation with idle.
- Files in the media folder are matched regardless of capital letters, so a skin pack with `Models/Player` is merged into `models/player` instead of being ignored.
- Weapon sway and CS:GO bob settings are saved. Previously they were reset to their defaults on every start.
- Scoped weapons no longer skip a zoom level on a slow tap.
- Removed the `mainui_english.txt` warning at startup.

### ⚡ Performance

- Menus are rendered at 45 FPS while open (`csd_menu_fps`, 0 disables the limit). Game logic, input and server continue at full rate.
- When the app loses focus the engine runs at about 10 FPS to reduce heat and battery use.
- The game pauses when the app is left and resumes on return. A pause set by the player is never undone.
- Particles that are behind the camera or fully faded are not submitted to the GPU.
- Sound mixer resampling uses fixed-point arithmetic.
- Link-time optimisation is enabled.
- The app's own files (touch controls, graphics, fonts and radio sounds) are packed into a single compressed file, `valve/extras.pk3`. The APK is about 8 MB smaller and the first start copies one file instead of hundreds. Game data is not included in it.
- The loader reads each folder once and skips files it has not changed, which shortens the start when the media folder holds many files.
- Reduced APK size: English only, training maps removed, unused code and libraries stripped.
- Touch buttons are drawn in a separate pass at native resolution.

## Playing on a local network

Hosting
1. Put the devices on the same network. A phone hotspot works: the host turns it on and the others connect to it.
2. Open New Game, choose a map and the number of players, and start. Bots fill the empty slots.
3. The address friends need appears on screen when the game starts, for example `connect 192.168.43.1:27015`. `csd_lancopy 1` also copies it to the clipboard. `myip` in the console shows it again and lists every address of the device. `csd_lanhint 0` turns the on-screen hint off.

Joining
- Open Find Servers and the LAN list. Hosts on the same network appear there.
- If a host does not show up, choose Add server and type its address, for example `192.168.43.1:27015`. The server is saved in the list for next time. You can also type the `connect` command from the host in the console.

Both devices must be on the same network. Mobile data and guest Wi-Fi networks that isolate devices will not work.

## Frequently used settings

| Setting | Effect |
| --- | --- |
| `cl_legs 1` | Show the player's body when looking down |
| `viewmodel_retract 1` | Move the weapon back near walls |
| `cl_utsounds 1` | Enable announcer sounds |
| `cl_csgo_bob 1` | Use the CS:GO weapon bob (`2` for the CS2 bob) |
| `cl_weaponsway 0` | Turn weapon sway off |
| `csd_lanhint 0` | Do not show the join address when hosting |
| `csd_lancopy 1` | Copy the join address to the clipboard when hosting |
| `gm_casual`, `gm_competitive`, `gm_deathmatch`, `gm_ffa`, `gm_gungame`, `gm_pistols`, `gm_awp`, `gm_knife`, `gm_scoutz` | Apply a game mode preset and restart the round (host only) |
| `chat_scroll_up` | Read older chat messages |
| `exec chatscroll.cfg` | Add the chat history buttons to your touch layout |
| `cl_killfade 1` | Flash the screen when you kill someone |
| `cl_crosshair_alpha 0.5` | Make the crosshair half transparent |
| `viewmodel_offset_x 1` | Move the weapon to the right (y is forward, z is up) |
| `hud_radar_mapscale_dynamic 1` | Scale the radar to fit all markers |
| `hud_draw_only_deathnotices 1` | Show only the kill feed |
| `csd_resscale 2` | Render at half the screen size |
| `csd_menu_fps 0` | Render menus without a frame limit |

## Credits

- [Xash3D FWGS](https://github.com/FWGS/xash3d-fwgs) for the engine
- The cs16-client project for the client
- ReGameDLL for the game logic
- Lev, author of the UTSounds plugin
- The GoldClient website, for the feature list this project drew from

Counter-Strike is a trademark of Valve Corporation.
