package su.xash.engine;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.ProgressDialog;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.res.AssetManager;
import android.graphics.Color;
import android.graphics.drawable.ColorDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * Launcher activity. On first launch (or after the APK is replaced) copies
 * assets/valve and assets/cstrike into the private game dir, then starts
 * XashActivity. The render resolution is chosen in game (Options > Video >
 * Video Modes); that menu stores it in the "csdroid" prefs and relaunches us.
 *
 * Runs in its own process (":loader") so it can outlive the game process.
 *
 * Look: the stock Android 4.x Holo dark ProgressDialog (still shipped in the
 * framework) on a plain black window. Nothing is drawn by hand.
 */
public class AssetLoaderActivity extends Activity {
	// Change launch arguments here.
	private static final String ARGS = "-console -log +sv_lan 1 +maxplayers 8 +map de_dust2";
	private static final String[] ROOTS = { "valve", "cstrike" };
	// Never overwritten once they exist (player settings).
	private static final Set<String> KEEP = new HashSet<>(Arrays.asList(
		"config.cfg", "opengl.cfg", "video.cfg", "listenserver.cfg", "touch.cfg"));
	// Folders created in the media dir so files can be dropped in without making them by hand.
	private static final String[] MEDIA_DIRS = {
		"valve/sound", "valve/sprites", "valve/models", "valve/maps",
		"cstrike", "cstrike/maps", "cstrike/sound", "cstrike/sprites", "cstrike/gfx",
		"cstrike/overviews", "cstrike/resource", "cstrike/media",
		"cstrike/models/player/leet", "cstrike/models/player/terror",
		"cstrike/models/player/arctic", "cstrike/models/player/guerilla",
		"cstrike/models/player/urban", "cstrike/models/player/gsg9",
		"cstrike/models/player/sas", "cstrike/models/player/gign",
		"cstrike/models/player/vip"
	};

	private final Handler ui = new Handler(Looper.getMainLooper());
	private ProgressDialog pd;
	private boolean relaunch;
	private String curStatus = "", curFile = "", curDetails = "";

	@Override
	protected void onCreate(Bundle b) {
		setTheme(android.R.style.Theme_Holo_NoActionBar_Fullscreen);
		super.onCreate(b);
		relaunch = getIntent().getBooleanExtra("relaunch", false);
		getWindow().setBackgroundDrawable(new ColorDrawable(Color.BLACK));

		int[] r0 = readRes();
		String res = (r0[0] > 0 && r0[1] > 0) ? r0[0] + " x " + r0[1] : "native resolution";
		pd = new ProgressDialog(this, AlertDialog.THEME_HOLO_DARK);
		pd.setTitle(relaunch ? "Applying resolution" : "Counter Strike Android");
		pd.setProgressStyle(ProgressDialog.STYLE_HORIZONTAL);
		pd.setIndeterminate(true);
		pd.setCancelable(false);
		pd.setCanceledOnTouchOutside(false);
		curStatus = relaunch ? "Restarting at " + res : "Preparing game data";
		curDetails = "Render size: " + res;
		pd.setMessage(msg());
		pd.show();
		new Thread(this::run, "asset-loader").start();
	}

	/** Three fixed lines so the dialog does not change height while files scroll by. */
	private String msg() {
		return curStatus + "\n" + curFile + "\n" + curDetails;
	}

	private void refresh() {
		if (pd != null) pd.setMessage(msg());
	}

	/** Game runs from private storage: much faster file access than Android/media (FUSE). */
	private File baseDir() {
		File d = new File(getFilesDir(), "game");
		d.mkdirs();
		return d;
	}

	/** Import folder reachable from any file manager; files here are copied into the private game dir. */
	private File mediaDir() {
		try {
			File[] m = getExternalMediaDirs();
			if (m != null && m.length > 0 && m[0] != null && (m[0].isDirectory() || m[0].mkdirs())) return m[0];
		} catch (Throwable ignored) {}
		File d = getExternalFilesDir(null);
		if (d == null) d = getFilesDir();
		return d;
	}

	private String stamp() {
		try {
			PackageInfo pi = getPackageManager().getPackageInfo(getPackageName(), 0);
			return pi.lastUpdateTime + ":" + pi.versionCode;
		} catch (Exception e) { return "0"; }
	}

	// progress bookkeeping (loader thread only)
	private long bytesDone, startMs, lastUi;

	private void run() {
		try {
			File base = baseDir();
			File marker = new File(base, ".assets_stamp");
			boolean fresh = !marker.exists();
			String st = stamp();
			AssetManager am = getAssets();

			boolean done = marker.exists() && st.equals(readText(marker));
			if (!done) {
				List<String> files = new ArrayList<>();
				for (String r : ROOTS) walk(am, r, files);
				int total = files.size();
				startMs = System.currentTimeMillis();
				post("Installing game data", "", 0, Math.max(1, total), total);
				for (int i = 0; i < total; i++) {
					String p = files.get(i);
					bytesDone += copy(am, p, new File(base, p));
					long now = System.currentTimeMillis();
					if (now - lastUi > 120) { lastUi = now; post("Installing game data", p, i + 1, total, total); }
				}
				post("Installing game data", "", total, Math.max(1, total), total);
				writeText(marker, st);
			}

			ui.post(() -> {
				curStatus = "Checking for new files";
				curFile = "";
				pd.setIndeterminate(true);
				refresh();
			});
			File media = mediaDir();
			for (String d : MEDIA_DIRS) new File(media, d).mkdirs();
			for (String r : ROOTS) syncDir(new File(media, r), new File(base, r), fresh);

			for (String r : ROOTS) {
				if (!hasData(new File(base, r))) {
					ui.post(() -> {
						pd.dismiss();
						new AlertDialog.Builder(this, AlertDialog.THEME_HOLO_DARK)
							.setTitle("Game files missing")
							.setMessage("Copy your valve and cstrike folders to:\n\n" + media.getAbsolutePath()
								+ "\n\nThen open the app again.")
							.setCancelable(false)
							.setPositiveButton("Close", (d, w) -> finish())
							.show();
					});
					marker.delete();
					return;
				}
			}

			int[] rr = readRes();
			int fw = rr[0], fh = rr[1];
			ui.post(() -> {
				pd.setTitle(relaunch ? "Applying resolution" : "Counter Strike Android");
				curStatus = "Starting Counter-Strike 1.6";
				curFile = "";
				pd.setIndeterminate(false);
				pd.setMax(1);
				pd.setProgress(1);
				refresh();
			});
			ui.postDelayed(() -> launch(base, fw, fh), 300);
		} catch (Throwable t) {
			ui.post(() -> { pd.setTitle("Load failed"); curStatus = String.valueOf(t); curFile = ""; curDetails = ""; refresh(); });
		}
	}

	/** Saved render size ("W H" in files/csd_res.txt, written by the game); a plain file because
	 *  this process can stay cached and would otherwise read stale SharedPreferences. 0 0 = native. */
	private int[] readRes() {
		try {
			String[] t = readText(new File(getFilesDir(), "csd_res.txt")).split("\\s+");
			int w = Integer.parseInt(t[0]), h = Integer.parseInt(t[1]);
			if (w >= 160 && h >= 120) return new int[] { w, h };
		} catch (Exception ignored) {}
		return new int[] { 0, 0 };
	}

	private void post(String s, String f, int i, int max, int total) {
		final long bytes = bytesDone;
		final long el = Math.max(1, System.currentTimeMillis() - startMs);
		ui.post(() -> {
			curStatus = s;
			curFile = f.length() > 44 ? "\u2026" + f.substring(f.length() - 43) : f;
			if (total > 0)
				curDetails = String.format(Locale.US, "%.1f MB  \u2022  %.1f MB/s",
					bytes / 1048576.0, bytes / 1048576.0 / (el / 1000.0));
			pd.setIndeterminate(false);
			pd.setMax(max);
			pd.setProgress(i);
			refresh();
		});
	}

	private void launch(File base, int fw, int fh) {
		Intent i = new Intent(this, XashActivity.class)
			.putExtra("gamedir", "cstrike")
			.putExtra("basedir", base.getAbsolutePath())
			.putExtra("gamelibdir", getApplicationInfo().nativeLibraryDir)
			.putExtra("argv", ARGS)
			.putExtra("package", getPackageName());
		if (fw > 0 && fh > 0) i.putExtra("fixedw", fw).putExtra("fixedh", fh);
		startActivity(i);
		finish();
	}

	private static void walk(AssetManager am, String path, List<String> out) throws Exception {
		String[] kids = am.list(path);
		if (kids == null || kids.length == 0) {
			// file (or empty dir); skip placeholders
			if (!path.endsWith(".keep")) {
				try (InputStream in = am.open(path)) { out.add(path); } catch (Exception ignored) {}
			}
			return;
		}
		for (String k : kids) walk(am, path + "/" + k, out);
	}

	private long copy(AssetManager am, String asset, File dst) throws Exception {
		if (dst.exists() && KEEP.contains(dst.getName())) return 0;
		File parent = dst.getParentFile();
		if (parent != null) parent.mkdirs();
		long total = 0;
		try (InputStream in = am.open(asset); OutputStream out = new FileOutputStream(dst)) {
			byte[] buf = new byte[1 << 16];
			int n;
			while ((n = in.read(buf)) > 0) { out.write(buf, 0, n); total += n; }
		}
		return total;
	}

	/** Copy new/changed files from the media folder into the private game dir. */
	private void syncDir(File src, File dst, boolean fresh) {
		File[] kids = src.listFiles();
		if (kids == null) return;
		for (File k : kids) {
			String n = k.getName();
			if (n.startsWith(".")) continue;
			File d = new File(dst, n);
			if (k.isDirectory()) { syncDir(k, d, fresh); continue; }
			boolean keep = KEEP.contains(n);
			boolean doCopy;
			// Settings files (config.cfg, ...) are kept, but a copy you put in the media folder is imported
			// whenever you replace or edit it. A small .src note remembers which version was imported last.
			File rec = new File(d.getPath() + ".src");
			String sig = k.length() + ":" + k.lastModified();
			if (!d.exists()) doCopy = true;
			else if (keep) {
				if (fresh) doCopy = true;
				else if (!rec.exists()) {
					// first time this file is seen: just remember it, never overwrite the live settings
					try { writeText(rec, sig); } catch (Exception ignored) {}
					doCopy = false;
				} else doCopy = !sig.equals(readText(rec));
			}
			else doCopy = k.length() != d.length() || k.lastModified() != d.lastModified();
			if (!doCopy) continue;
			ui.post(() -> { curStatus = "Importing new files"; curFile = n; refresh(); });
			try {
				if (keep && d.exists()) copyFile(d, new File(d.getPath() + ".csdbak")); // safety copy of the live file
				copyFile(k, d);
				if (keep) writeText(rec, sig);
			} catch (Exception e) { android.util.Log.e("CSD", "copy failed: " + k, e); }
		}
	}

	private static void copyFile(File src, File dst) throws Exception {
		File parent = dst.getParentFile();
		if (parent != null) parent.mkdirs();
		try (InputStream in = new java.io.FileInputStream(src); OutputStream out = new FileOutputStream(dst)) {
			byte[] buf = new byte[1 << 16];
			int n;
			while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
		}
		dst.setLastModified(src.lastModified());
	}

	private static boolean hasData(File dir) {
		File[] f = dir.listFiles();
		if (f == null) return false;
		for (File x : f) if (!x.getName().startsWith(".")) return true;
		return false;
	}

	private static String readText(File f) {
		try (InputStream in = new java.io.FileInputStream(f)) {
			java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
			byte[] buf = new byte[4096];
			int n;
			while ((n = in.read(buf)) > 0) bo.write(buf, 0, n);
			return new String(bo.toByteArray()).trim();
		} catch (Exception e) { return ""; }
	}

	private static void writeText(File f, String s) throws Exception {
		try (FileOutputStream o = new FileOutputStream(f)) { o.write(s.getBytes()); }
	}
}
