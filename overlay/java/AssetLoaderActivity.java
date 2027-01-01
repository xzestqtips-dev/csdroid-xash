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
import android.system.ErrnoException;
import android.system.Os;
import android.system.OsConstants;
import android.system.StructStat;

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
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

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
	private static final String ARGS = "-console -ref gles3compat -dll @yapb +sv_lan 1 +maxplayers 8 +map de_dust2";
	private static final String[] ROOTS = { "valve", "cstrike" };
	// Never overwritten once they exist (player settings).
	private static final Set<String> KEEP = new HashSet<>(Arrays.asList(
		"config.cfg", "userconfig.cfg", "opengl.cfg", "video.cfg", "listenserver.cfg", "touch.cfg", "autoexec.cfg"));

	private final Handler ui = new Handler(Looper.getMainLooper());
	// Relative paths ("cstrike/models/v_ak47.mdl") the loader copied from the media folder.
	// Only these are ever restored/removed, whatever their file type.
	private final Set<String> imported = new HashSet<>();
	private final java.util.Map<String, java.util.Map<String, String>> listings = new java.util.HashMap<>();
	// Media folder contents read ahead in parallel (see scanMedia): directory path to its entries.
	private final java.util.Map<String, Ent[]> scan = new ConcurrentHashMap<>();
	private static final int SCAN_THREADS = 6;
	private File mediaRoot;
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
		pd.setTitle(relaunch ? "Applying resolution" : "Goldclient Mobile");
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
			listings.clear(); // the media folder may have changed since the last run
			File base = baseDir();
			// one-time: drop old saved video settings so the new defaults apply
			File dv = new File(base, ".defaults_v1");
			if (!dv.exists()) {
				for (String r : ROOTS) new File(new File(base, r), "opengl.cfg").delete();
				writeText(dv, "1");
			}
			File marker = new File(base, ".assets_stamp");
			boolean fresh = !marker.exists();
			String st = stamp();
			AssetManager am = getAssets();

			boolean done = marker.exists() && st.equals(readText(marker));
			if (!done) {
				installAssets(am, base);
				writeText(marker, st);
			}

			ui.post(() -> {
				curStatus = "Checking for new files";
				curFile = "";
				pd.setIndeterminate(true);
				refresh();
			});
			File media = mediaDir();
			makeFolders(media);
			syncMedia(am, media, base, fresh);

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

			fixScoreButton(base);
			showJoystick(base);
			int[] rr = readRes();
			int fw = rr[0], fh = rr[1];
			ui.post(() -> {
				pd.setTitle(relaunch ? "Applying resolution" : "Goldclient Mobile");
				curStatus = "Starting Goldclient Mobile";
				curFile = "";
				pd.setIndeterminate(false);
				pd.setMax(1);
				pd.setProgress(1);
				refresh();
			});
			ui.post(() -> launch(base, fw, fh)); // was postDelayed(300): a fixed wait on every launch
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

	/** One bundled file, as the APK's own zip index describes it. */
	private static final class Asset {
		final String path; final long crc, size;
		Asset(String path, long crc, long size) { this.path = path; this.crc = crc; this.size = size; }
		String sig() { return crc + ":" + size; }
	}

	/** Bundled game files (assets/valve, assets/cstrike) from the APK's zip directory: names, CRCs and
	 *  sizes without opening or unpacking anything. Null if the APK can't be read this way. */
	private List<Asset> listApkAssets() {
		try (java.util.zip.ZipFile z = new java.util.zip.ZipFile(getApplicationInfo().sourceDir)) {
			List<Asset> out = new ArrayList<>();
			for (java.util.Enumeration<? extends java.util.zip.ZipEntry> en = z.entries(); en.hasMoreElements();) {
				java.util.zip.ZipEntry ze = en.nextElement();
				String n = ze.getName();
				if (ze.isDirectory() || !n.startsWith("assets/") || n.endsWith(".keep")) continue;
				String p = n.substring("assets/".length());
				for (String r : ROOTS) {
					if (p.startsWith(r + "/")) { out.add(new Asset(p, ze.getCrc(), ze.getSize())); break; }
				}
			}
			return out;
		} catch (Throwable t) {
			android.util.Log.w("csdroid", "APK asset index unavailable, installing everything: " + t);
			return null;
		}
	}

	private static final int INSTALL_THREADS = Math.max(2, Math.min(4, Runtime.getRuntime().availableProcessors()));

	/** Puts the bundled game files into the private game dir after an APK update.
	 *  Before, every update re-copied every file one by one. Now the APK's CRC list is compared with
	 *  the one saved at the last install (".assets_index") and only new or changed files are copied,
	 *  several at a time. A file is also copied again if it is missing, has the wrong size, or was
	 *  modified since (bundled files keep a fixed 1000 ms mtime, see copy()), so the result is the
	 *  same as a full re-copy. */
	private void installAssets(AssetManager am, File base) throws Exception {
		long t0 = System.currentTimeMillis();
		List<Asset> apk = listApkAssets();
		if (apk == null) { installAllSlow(am, base); return; }

		File idxFile = new File(base, ".assets_index");
		java.util.Map<String, String> old = new java.util.HashMap<>();
		for (String line : readText(idxFile).split("\n")) {
			int tab = line.indexOf('\t');
			if (tab > 0) old.put(line.substring(0, tab), line.substring(tab + 1).trim());
		}

		List<Asset> todo = new ArrayList<>();
		for (Asset a : apk) {
			File d = new File(base, a.path);
			boolean same = a.sig().equals(old.get(a.path)) && d.isFile() && d.length() == a.size && d.lastModified() <= 2000;
			if (!same) todo.add(a);
		}

		final int total = todo.size();
		final Set<String> skippedAll;
		if (total > 0) {
			// create the folders first, so the workers never race on mkdirs
			Set<File> dirs = new HashSet<>();
			for (Asset a : todo) { File p = new File(base, a.path).getParentFile(); if (p != null) dirs.add(p); }
			for (File d : dirs) d.mkdirs();

			startMs = System.currentTimeMillis();
			bytesDone = 0;
			post("Installing game data", "", 0, total, total);
			final java.util.concurrent.atomic.AtomicLong bytes = new java.util.concurrent.atomic.AtomicLong();
			final java.util.concurrent.atomic.AtomicInteger finished = new java.util.concurrent.atomic.AtomicInteger();
			final java.util.concurrent.atomic.AtomicReference<String> last = new java.util.concurrent.atomic.AtomicReference<>("");
			final Set<String> skipped = java.util.Collections.synchronizedSet(new HashSet<String>());
			ExecutorService pool = Executors.newFixedThreadPool(INSTALL_THREADS);
			List<Future<Void>> fs = new ArrayList<>();
			for (final Asset a : todo) {
				fs.add(pool.submit(() -> {
					File dst = new File(base, a.path);
					if (dst.exists() && KEEP.contains(dst.getName())) { finished.incrementAndGet(); return null; }
					InputStream in;
					try { in = am.open(a.path); } catch (Exception ex) {
						// same as the old file scan: an asset that cannot be opened is left out, not fatal
						android.util.Log.w("csdroid", "skipped unreadable asset " + a.path + ": " + ex);
						skipped.add(a.path);
						finished.incrementAndGet();
						return null;
					}
					try (InputStream i = in) { bytes.addAndGet(copyStream(i, dst)); }
					last.set(a.path);
					finished.incrementAndGet();
					return null;
				}));
			}
			pool.shutdown();
			try {
				while (!pool.awaitTermination(120, java.util.concurrent.TimeUnit.MILLISECONDS)) {
					bytesDone = bytes.get();
					post("Installing game data", last.get(), finished.get(), total, total);
				}
			} finally {
				pool.shutdownNow();
			}
			bytesDone = bytes.get();
			for (Future<Void> f : fs) {
				try { f.get(); } catch (java.util.concurrent.ExecutionException e) {
					Throwable c = e.getCause();
					throw c instanceof Exception ? (Exception) c : e;
				}
			}
			post("Installing game data", "", total, total, total);
			skippedAll = skipped;
		} else skippedAll = java.util.Collections.emptySet();

		// saved only after every copy succeeded, so a failed install is retried in full next time;
		// unreadable assets are left out so they are tried again on the next update
		java.util.TreeMap<String, String> sorted = new java.util.TreeMap<>();
		for (Asset a : apk) if (!skippedAll.contains(a.path)) sorted.put(a.path, a.sig());
		StringBuilder sb = new StringBuilder();
		for (java.util.Map.Entry<String, String> e : sorted.entrySet()) sb.append(e.getKey()).append('\t').append(e.getValue()).append('\n');
		if (!sb.toString().trim().equals(readText(idxFile))) writeText(idxFile, sb.toString());
		android.util.Log.i("csdroid", "asset install: " + total + " of " + apk.size() + " file(s) copied in "
			+ (System.currentTimeMillis() - t0) + " ms");
	}

	/** The original way: list every asset through AssetManager and copy all of them in order. Only used
	 *  when the APK's zip index can't be read. */
	private void installAllSlow(AssetManager am, File base) throws Exception {
		List<String> files = new ArrayList<>();
		for (String r : ROOTS) walk(am, r, files);
		int total = files.size();
		startMs = System.currentTimeMillis();
		bytesDone = 0;
		post("Installing game data", "", 0, Math.max(1, total), total);
		for (int i = 0; i < total; i++) {
			String p = files.get(i);
			bytesDone += copy(am, p, new File(base, p));
			long now = System.currentTimeMillis();
			if (now - lastUi > 120) { lastUi = now; post("Installing game data", p, i + 1, total, total); }
		}
		post("Installing game data", "", total, Math.max(1, total), total);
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
		try (InputStream in = am.open(asset)) { return copyStream(in, dst); }
	}

	/** Writes the stream to dst and marks it "bundled" (mtime 1000 ms), which prune() relies on. */
	private static long copyStream(InputStream in, File dst) throws Exception {
		File parent = dst.getParentFile();
		if (parent != null) parent.mkdirs();
		long total = 0;
		try (OutputStream out = new FileOutputStream(dst)) {
			byte[] buf = new byte[1 << 16];
			int n;
			while ((n = in.read(buf)) > 0) { out.write(buf, 0, n); total += n; }
		}
		dst.setLastModified(1000L);
		return total;
	}


	private static final Set<String> PRUNE = new HashSet<>(Arrays.asList(
		"wad", "mdl", "spr", "wav", "mp3", "tga", "bmp", "png", "res", "bsp", "nav"));

	/** The child of dir with this name, ignoring case, so "Models/Player" from a skin pack goes
	 *  into the game's "models/player" instead of creating a second folder beside it. */
	private File child(File dir, String name) {
		String real = listing(dir).get(name.toLowerCase(Locale.ROOT));
		return new File(dir, real != null ? real : name);
	}

	/** Lower-case name to real name. Each folder is read once per launch: listing the media
	 *  folder is slow, and doing it for every file made the check take far too long. */
	private java.util.Map<String, String> listing(File dir) {
		java.util.Map<String, String> m = listings.get(dir.getPath());
		if (m == null) {
			m = new java.util.HashMap<>();
			Ent[] pre = scan.get(dir.getPath()); // media folders were already read by scanMedia
			if (pre != null) {
				for (Ent e : pre) m.put(e.name.toLowerCase(Locale.ROOT), e.name);
			} else if (inMedia(dir)) {
				// scanned and not there (or unreadable): nothing to list, no need to ask the FUSE layer
			} else {
				String[] all = dir.list();
				if (all != null) for (String x : all) m.put(x.toLowerCase(Locale.ROOT), x);
			}
			listings.put(dir.getPath(), m);
		}
		return m;
	}

	/** When a file is removed from the media folder, undo its import: if the APK ships an original
	 *  with the same path (a custom skin, map, sound, script... replaced it) put the original back,
	 *  otherwise delete the imported file. Works for every file type, because it only touches files
	 *  the loader itself imported (the ".imports" list); files the game writes (saved touch layouts,
	 *  fps config, saves) are never in that list. Older imports without an entry are still handled
	 *  for the common asset types. */
	private void prune(AssetManager am, String rel, File src, File dst) {
		File[] mine = dst.listFiles();
		if (mine == null) return;
		for (File d : mine) {
			String n = d.getName();
			if (n.startsWith(".") || n.equals("screenshots") || n.equals("tempdecal.wad") || KEEP.contains(n)) continue;
			String rp = rel + "/" + n;
			if (d.isDirectory()) {
				File s = child(src, n);
				prune(am, rp, s, d);
				String[] left = d.list();
				// the media folder no longer has it (answered by the listing, not another FUSE call)
				if (left != null && left.length == 0 && !listing(src).containsKey(n.toLowerCase(Locale.ROOT))) d.delete();
				continue;
			}
			boolean known = imported.contains(rp);
			// bundled asset, untouched: nothing to undo, so don't look it up
			if (!known && d.lastModified() <= 2000) continue;
			if (listing(src).containsKey(n.toLowerCase(Locale.ROOT))) continue;
			if (!known) {
				int dot = n.lastIndexOf(".");
				if (dot < 0 || !PRUNE.contains(n.substring(dot + 1).toLowerCase())) continue;
			}
			imported.remove(rp);
			boolean bundled = false;
			try (InputStream in = am.open(rp)) { bundled = true; } catch (Exception ignored) {}
			if (bundled) {
				try { copy(am, rp, d); continue; } // restores the original, mtime back to "bundled"
				catch (Exception e) { android.util.Log.e("csdroid", "restore failed: " + rp, e); }
			}
			d.delete();
		}
	}

	/** One entry of a media folder: name, type, size and mtime (seconds, as stat reports them). */
	private static final class Ent {
		final String name; final boolean dir; final long size, mtime;
		Ent(String name, boolean dir, long size, long mtime) { this.name = name; this.dir = dir; this.size = size; this.mtime = mtime; }
	}

	/** A file to copy into the game dir. rel is its ".imports" entry, or null for protected configs. */
	private static final class Job {
		final File src, dst; final String rel; final long size;
		Job(File src, File dst, String rel, long size) { this.src = src; this.dst = dst; this.rel = rel; this.size = size; }
	}

	/** Reads the whole media tree into {@link #scan} before anything else looks at it.
	 *  Android/media sits on a FUSE layer where every File call (isDirectory, length, lastModified,
	 *  list) is its own slow round trip and they used to run one after another, so a big skin or map
	 *  pack took ages just to be checked. This does a single stat per file and reads several folders
	 *  at the same time, one directory level per round. */
	private void scanMedia(File media) {
		ExecutorService pool = Executors.newFixedThreadPool(SCAN_THREADS);
		try {
			List<File> level = new ArrayList<>();
			for (String r : ROOTS) level.add(new File(media, r));
			while (!level.isEmpty()) {
				List<Future<List<File>>> round = new ArrayList<>();
				for (final File d : level) round.add(pool.submit(() -> statDir(d)));
				List<File> next = new ArrayList<>();
				for (Future<List<File>> f : round) {
					try { next.addAll(f.get()); } catch (Exception e) { android.util.Log.e("csdroid", "scan failed", e); }
				}
				level = next;
			}
		} finally {
			pool.shutdown();
		}
	}

	/** True for the media valve/cstrike trees scanMedia covers (not the private game dir, which can
	 *  sit beside the media folder when there is no external storage). */
	private boolean inMedia(File f) {
		if (mediaRoot == null) return false;
		String p = f.getPath();
		for (String r : ROOTS) {
			String root = new File(mediaRoot, r).getPath();
			if (p.equals(root) || p.startsWith(root + "/")) return true;
		}
		return false;
	}

	/** Stats every entry of one folder into {@link #scan}; returns its sub folders. */
	private List<File> statDir(File d) {
		List<File> subs = new ArrayList<>();
		String[] names = d.list();
		if (names == null) return subs; // missing or unreadable: scan stays empty for it
		Ent[] out = new Ent[names.length];
		int n = 0;
		for (String name : names) {
			if (name.startsWith(".")) continue;
			File f = new File(d, name);
			try {
				StructStat st = Os.stat(f.getPath()); // follows links, like File.length() did
				boolean dir = OsConstants.S_ISDIR(st.st_mode);
				out[n++] = new Ent(name, dir, st.st_size, st.st_mtime);
				if (dir) subs.add(f);
			} catch (ErrnoException e) {
				android.util.Log.w("csdroid", "skipped " + f + ": " + e.getMessage());
			}
		}
		scan.put(d.getPath(), Arrays.copyOf(out, n));
		return subs;
	}

	/** Brings the private game dir in line with the media folder: undo removed imports, copy new and
	 *  changed files, and rewrite the ".imports" list only if it changed. */
	private void syncMedia(AssetManager am, File media, File base, boolean fresh) {
		long t0 = System.currentTimeMillis();
		scan.clear();
		mediaRoot = media;
		scanMedia(media);
		long t1 = System.currentTimeMillis();

		File manifest = new File(base, ".imports");
		String oldManifest = readText(manifest);
		imported.clear();
		for (String line : oldManifest.split("\n")) {
			line = line.trim();
			if (!line.isEmpty()) imported.add(line);
		}

		List<Job> jobs = new ArrayList<>();
		for (String r : ROOTS) {
			File ms = new File(media, r);
			File ds = new File(base, r);
			if (scan.containsKey(ms.getPath())) prune(am, r, ms, ds);
			syncDir(ms, ds, r, fresh, jobs);
		}
		long t2 = System.currentTimeMillis();

		runJobs(jobs);
		syncCfg(media, base);

		StringBuilder mb = new StringBuilder();
		for (String e : new java.util.TreeSet<>(imported)) mb.append(e).append('\n');
		if (!mb.toString().trim().equals(oldManifest)) {
			try { writeText(manifest, mb.toString()); } catch (Exception e) { android.util.Log.e("csdroid", "manifest write failed", e); }
		}
		android.util.Log.i("csdroid", "media sync: scan " + (t1 - t0) + " ms, compare " + (t2 - t1)
			+ " ms, copy " + (System.currentTimeMillis() - t2) + " ms, " + jobs.size() + " file(s)");
	}

	/** Empty folders that show where things go, plus a short guide. */
	private static void makeFolders(File media) {
		for (String d : new String[] { "maps", "models", "models/player", "sound", "sprites", "gfx/env", "overviews" })
			new File(media, "cstrike/" + d).mkdirs();
		new File(media, "valve").mkdirs();
		File help = new File(media, "README.txt");
		if (help.exists()) return;
		try {
			writeText(help, "Copy your game files into valve/ and cstrike/, then reopen the app.\n\n"
				+ "cstrike/                autoexec.cfg, userconfig.cfg, other .cfg files, .wad files\n"
				+ "cstrike/maps/           .bsp maps (with their .res and .txt files)\n"
				+ "cstrike/models/         weapon and object models (.mdl)\n"
				+ "cstrike/models/player/  player skins, one folder per skin\n"
				+ "cstrike/sound/          sounds (.wav)\n"
				+ "cstrike/sprites/        sprites (.spr) and HUD text files\n"
				+ "cstrike/gfx/env/        skyboxes\n"
				+ "cstrike/overviews/      radar overviews\n");
		} catch (Exception e) {
			android.util.Log.e("csdroid", "could not write README", e);
		}
	}

	/** cfg files in valve/ and cstrike/ go both ways, so they can be read and edited in the media
	 *  folder. A media file that was edited or added wins; otherwise the game's copy is written out. */
	static void syncCfg(File media, File base) {
		File state = new File(base, ".cfgsync"); // name, media mtime, media size, U(ser) or G(ame)
		java.util.Map<String, String[]> last = new java.util.HashMap<>();
		for (String line : readText(state).split("\n")) {
			String[] v = line.split("\t");
			if (v.length == 4) last.put(v[0], v);
		}
		StringBuilder out = new StringBuilder();
		for (String r : ROOTS) {
			File md = new File(media, r), gd = new File(base, r);
			Set<String> names = new java.util.TreeSet<>();
			for (File d : new File[] { md, gd }) {
				String[] l = d.list();
				if (l != null) for (String n : l) if (n.endsWith(".cfg") && !n.startsWith(".")) names.add(n);
			}
			for (String n : names) {
				File m = new File(md, n), g = new File(gd, n);
				String rel = r + "/" + n;
				String[] o = last.get(rel);
				try {
					boolean edited = m.isFile() && (o == null
						|| !o[1].equals(Long.toString(m.lastModified())) || !o[2].equals(Long.toString(m.length())));
					boolean user = edited || (m.isFile() && o != null && o[3].equals("U"));
					if (edited || (user && !KEEP.contains(n))) copyCfg(m, g);
					else if (g.isFile()) copyCfg(g, m);
					if (m.isFile()) out.append(rel).append('\t').append(m.lastModified()).append('\t')
						.append(m.length()).append('\t').append(user ? "U" : "G").append('\n');
				} catch (Exception e) {
					android.util.Log.e("csdroid", "cfg sync failed: " + rel, e);
				}
			}
		}
		try { writeText(state, out.toString()); } catch (Exception e) { android.util.Log.e("csdroid", "cfg state write failed", e); }
	}

	private static void copyCfg(File from, File to) throws Exception {
		String data = readRaw(from);
		if (to.isFile() && data.equals(readRaw(to))) return;
		to.getParentFile().mkdirs();
		try (FileOutputStream o = new FileOutputStream(to)) { o.write(data.getBytes("ISO-8859-1")); }
	}

	/** Byte-exact contents (ISO-8859-1 maps every byte to one char). */
	private static String readRaw(File f) throws Exception {
		try (InputStream in = new java.io.FileInputStream(f)) {
			java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
			byte[] b = new byte[4096]; int n;
			while ((n = in.read(b)) > 0) bo.write(b, 0, n);
			return bo.toString("ISO-8859-1");
		}
	}

	/** Decide what to copy, from the scan alone (private storage is cheap, the media folder is not). */
	private void syncDir(File src, File dst, String rel, boolean fresh, List<Job> jobs) {
		Ent[] kids = scan.get(src.getPath());
		if (kids == null) return;
		for (Ent k : kids) {
			String n = k.name;
			File d = child(dst, n);
			String rn = d.getName();
			listing(dst).put(rn.toLowerCase(Locale.ROOT), rn);
			if (k.dir) { syncDir(new File(src, n), d, rel + "/" + rn, fresh, jobs); continue; }
			if (rel.indexOf('/') < 0 && n.endsWith(".cfg")) continue; // two-way, see syncCfg
			boolean keep = KEEP.contains(n);
			boolean exists = d.exists();
			boolean doCopy;
			if (!exists) doCopy = true;
			else if (keep) doCopy = fresh;
			else doCopy = k.size != d.length() || k.mtime * 1000L > d.lastModified() + 2000;
			if (!doCopy) { if (!keep && exists) imported.add(rel + "/" + rn); continue; }
			jobs.add(new Job(new File(src, n), d, keep ? null : rel + "/" + rn, k.size));
		}
	}

	/** Copies the jobs, with a progress bar over the total size and a throttled file name. */
	private void runJobs(List<Job> jobs) {
		if (jobs.isEmpty()) return;
		long totalBytes = 0;
		for (Job j : jobs) totalBytes += j.size;
		final int max = (int) Math.max(1, Math.min(Integer.MAX_VALUE, totalBytes >> 10)); // KB: fits an int up to 2 TB
		bytesDone = 0;
		startMs = System.currentTimeMillis();
		lastUi = 0;
		for (Job j : jobs) {
			try {
				copyFile(j, max);
				if (j.rel != null) imported.add(j.rel);
			} catch (Exception e) {
				android.util.Log.e("csdroid", "import failed: " + j.src, e);
				final String n = j.src.getName();
				ui.post(() -> { curDetails = "Import failed: " + n; refresh(); });
			}
		}
		post("Importing new files", "", max, max, jobs.size());
	}

	private void copyFile(Job j, int max) throws Exception {
		File parent = j.dst.getParentFile();
		if (parent != null) parent.mkdirs();
		try (InputStream in = new java.io.FileInputStream(j.src); OutputStream out = new FileOutputStream(j.dst)) {
			byte[] buf = new byte[1 << 18];
			int n;
			while ((n = in.read(buf)) > 0) {
				out.write(buf, 0, n);
				bytesDone += n;
				long now = System.currentTimeMillis();
				if (now - lastUi > 120) {
					lastUi = now;
					post("Importing new files", j.src.getName(), (int) Math.min(max, bytesDone >> 10), max, 1);
				}
			}
		}
	}

	/** Saved touch layouts still use the tap-to-open "scoreboard" overlay (a full-screen layer, so you
	 *  cannot move while it is open). Turn the score button into a hold-to-show "+showscores". */
	private static void fixScoreButton(File base) {
		java.util.regex.Pattern pat = java.util.regex.Pattern.compile("(touch_addbutton\\s+\"score\"\\s+\"[^\"]*\"\\s+)\"scoreboard\"");
		for (String r : ROOTS) {
			File d = new File(base, r);
			List<File> fs = new ArrayList<>();
			fs.add(new File(d, "touch.cfg"));
			for (String sub : new String[] { "touch_profiles", "touch_presets" }) {
				File[] l = new File(d, sub).listFiles();
				if (l != null) fs.addAll(Arrays.asList(l));
			}
			for (File f : fs) {
				if (!f.isFile() || !f.getName().endsWith(".cfg")) continue;
				try {
					String t = readText(f);
					String n = pat.matcher(t).replaceAll("$1\"+showscores\"");
					if (!n.equals(t)) writeText(f, n + "\n");
				} catch (Exception ignored) {}
			}
		}
	}

	/** Saved layouts can carry touch_move_indicator 0, which hides the joystick. Turn it back
	 *  on once, so a player who later switches it off keeps it off. */
	private static void showJoystick(File base) {
		File marker = new File(base, ".joystick_v1");
		if (marker.exists()) return;
		for (String r : ROOTS) {
			File f = new File(new File(base, r), "touch.cfg");
			if (!f.isFile()) continue;
			try {
				String t = readText(f);
				String n = t.replaceAll("touch_move_indicator\\s+\"0(\\.0*)?\"", "touch_move_indicator \"3\"");
				if (!n.equals(t)) writeText(f, n + "\n");
			} catch (Exception ignored) {}
		}
		try { writeText(marker, "1"); } catch (Exception ignored) {}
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
			byte[] b = new byte[4096]; int n;
			while ((n = in.read(b)) > 0) bo.write(b, 0, n);
			return new String(bo.toByteArray()).trim();
		} catch (Exception e) { return ""; }
	}

	private static void writeText(File f, String s) throws Exception {
		try (FileOutputStream o = new FileOutputStream(f)) { o.write(s.getBytes()); }
	}
}
