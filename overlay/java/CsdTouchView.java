package su.xash.engine;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.RectF;
import android.os.Build;
import android.util.SparseArray;
import android.view.MotionEvent;
import android.view.View;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.concurrent.ConcurrentLinkedQueue;

/**
 * CS-Droid gameplay touch controls. Buttons, commands and art live here; position, size and
 * visibility come from the old layout (touch.cfg), which the engine sends us, until changed in
 * this editor. Fingers that start on an engine menu button are passed through to it.
 */
public class CsdTouchView extends View {
	/** passes a finger to the engine; x and y are screen pixels */
	public interface Passthrough {
		void send(int device, int finger, int action, float x, float y, float pressure);
	}

	private static final class Btn {
		final String name, tex, cmd;
		float x1, y1, x2, y2;
		boolean shown; // default visibility
		boolean old; // the rect above came from the old layout
		float aspect; // old layout: height = width * aspect in screen pixels, 0 = use y2
		final float[] builtIn;
		final boolean builtInShown;
		float cx, cy, sw, sh;

		Btn(String name, String tex, String cmd, float x1, float y1, float x2, float y2, boolean shown) {
			this.name = name; this.tex = tex; this.cmd = cmd;
			this.x1 = x1; this.y1 = y1; this.x2 = x2; this.y2 = y2;
			this.shown = shown;
			builtIn = new float[] { x1, y1, x2, y2 };
			builtInShown = shown;
		}
	}

	private static Btn b(String name, String tex, String cmd, double x1, double y1, double x2, double y2) {
		return new Btn(name, "touch/gfx/" + tex, cmd, (float) x1, (float) y1, (float) x2, (float) y2, true);
	}

	private static Btn hidden(String name, String tex, String cmd, double x1, double y1, double x2, double y2) {
		return new Btn(name, "touch/gfx/" + tex, cmd, (float) x1, (float) y1, (float) x2, (float) y2, false);
	}

	/** keep the names in step with csdOwned[] in zzz-csd.sh */
	private final Btn[] buttons = {
		b("jump", "jump", "+jump", .90, .1422, 1, .32),
		b("walk", "walk", "+speed", .08, .7822, .18, .96),
		b("score", "score", "+showscores", .92, 0, 1, .1422),
		b("attack2", "attack2", "+attack2", .78, .1778, .86, .32),
		b("use", "use", "+use", .92, .3556, 1, .4978),
		b("reload", "reload", "+reload", 0, .5333, .10, .7111),
		b("say", "chat_all", "messagemode", .08, .2489, .14, .3556),
		b("say2", "chat_team", "messagemode2", .16, .2489, .22, .3556),
		b("change_team", "change_team", "chooseteam", 0, .8178, .06, .9244),
		b("flight", "flaghtlight", "impulse 100", .74, 0, .80, .1067),
		b("plus_nvg", "plus", "nvgadjustup", .70, .1067, .76, .2133),
		b("minus_nvg", "minus", "nvgadjustdown", .62, .1067, .68, .2133),
		b("nightvision", "nightvision", "nightvision", .66, 0, .72, .1067),
		b("w1", "w_rifle", "slot1", .10, 0, .16, .1067),
		b("w2", "w_pistol", "slot2", .18, 0, .24, .1067),
		b("w3", "w_knife", "slot3", .26, 0, .32, .1067),
		b("w4", "w_grenade", "slot4", .10, .1422, .16, .2489),
		b("w5", "w_c4", "slot5", .18, .1422, .24, .2489),
		b("buy", "buy", "buy", .46, .8533, .54, .9956),
		b("drop", "drop", "drop", .38, 0, .44, .1067),
		b("light", "light", "@light", .58, 0, .64, .1067),
		hidden("cancelselect", "exit", "cancelselect", .48, .1422, .54, .2489),
		hidden("invprev", "left", "invprev", 0, .7111, .06, .8178),
		hidden("invnext", "right", "invnext", .06, .7111, .12, .8178),
		b("radio", "radio", "showvguimenu 38", 0, .3911, .06, .4978),
		b("spraypaint", "spraypaint", "impulse 201", .82, 0, .88, .1067),
		b("attack", "attack", "+attack", .78, .3911, .90, .6044),
		b("duck", "duck", "+duck", .90, .7111, 1, .8889),
		b("chat", "chat", "@chat", 0, .2489, .06, .3556),
		hidden("duck_sw", "duck", "crouchtoggle", .80, .7111, .90, .8889),
		new Btn("show_numbers", "touch_default/show_weapons", "exec touch_default/numbers.cfg",
				.46f, .7111f, .54f, .8533f, false),
		b("cmd", "cmdmenu", "exec touch/cmd/cmd", .36, .1422, .42, .2489),
		b("bots", "botmenu", "exec touch/bots/bots", .28, .1422, .34, .2489),
		b("menu", "menu", "escape", .01, .02, .09, .12), // no picture: labelled circle
		b("say_up", "plus", "chat_scroll_up", .24, .2489, .30, .3556),
		b("say_down", "minus", "chat_scroll_down", .32, .2489, .38, .3556),
	};

	// the movement stick: joystick art, fixed place, moves like W A S D. bounds() makes it a square from its centre
	private final Btn move = new Btn("dpad", "touch/gfx/joy", "_move", .09f, .57f, .21f, .81f, true);

	private static final class Finger {
		Btn btn;
		float x, y, ox, oy;
		int device;
		boolean look, stick, pass;
	}

	private final SparseArray<Finger> fingers = new SparseArray<>();
	private final ConcurrentLinkedQueue<String> commands = new ConcurrentLinkedQueue<>();
	private final ArrayList<float[]> menus = new ArrayList<>(); // engine buttons, screen fractions
	private final HashMap<String, Bitmap> textures = new HashMap<>();
	private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
	private final RectF rect = new RectF();
	private final SharedPreferences prefs;
	private final Passthrough pass;
	View game; // the game surface; smaller than this view with black bars
	private final int[] gameAt = new int[2], viewAt = new int[2];
	private float side, forward, lookX, lookY;
	private int alpha;
	private boolean editing, chatOpen, lightOpen, nvgOpen;
	private Btn selected;

	public CsdTouchView(Context c, Passthrough pass) {
		super(c);
		this.pass = pass;
		prefs = c.getSharedPreferences("csdtouch2", Context.MODE_PRIVATE);
		alpha = prefs.getInt("alpha", 110);
		for (Btn b : buttons) place(b);
		place(move);
		loadTextures(c);
	}

	private void loadTextures(Context c) {
		try (java.util.zip.ZipInputStream z = new java.util.zip.ZipInputStream(c.getAssets().open("valve/extras.pk3"))) {
			for (java.util.zip.ZipEntry e; (e = z.getNextEntry()) != null; ) {
				String n = e.getName();
				if ((!n.startsWith("touch") && !n.equals("gfx/touch/stick_thumb.png")) || !n.endsWith(".png")) continue;
				Bitmap bm = BitmapFactory.decodeStream(z);
				if (bm != null) textures.put(n.substring(0, n.length() - 4), bm);
			}
		} catch (java.io.IOException e) {
			android.util.Log.e("CsdTouchView", "textures", e); // buttons fall back to labels
		}
	}

	private void place(Btn b) {
		b.cx = prefs.getFloat(b.name + ".x", (b.x1 + b.x2) / 2);
		b.cy = prefs.getFloat(b.name + ".y", (b.y1 + b.y2) / 2);
		float s = prefs.getFloat(b.name + ".s", 1); // saved by the previous editor
		b.sw = prefs.getFloat(b.name + ".sw", s);
		b.sh = prefs.getFloat(b.name + ".sh", s);
	}

	/** the client's own default layout uses other names for two buttons */
	private static String alias(String name) {
		if (name.equals("exit")) return "cancelselect";
		if (name.equals("numbers")) return "show_numbers";
		return name;
	}

	private void applyOldLayout(HashMap<String, float[]> old) {
		// a button the old layout does not have starts hidden, unless it sent no buttons at all
		boolean any = old.size() > (old.containsKey("move") ? 1 : 0);
		for (Btn b : buttons) {
			float[] r = b.name.equals("menu") ? null : old.get(b.name);
			use(b, r);
			b.shown = b.name.equals("menu") || (r != null ? r[4] == 0 : !any && b.builtInShown);
			place(b);
		}
		place(move); // the D-pad does not take the old layout's big movement area
	}

	private static void use(Btn b, float[] r) {
		b.old = r != null;
		b.aspect = r != null ? r[5] : 0;
		float[] s = r != null ? r : b.builtIn;
		b.x1 = s[0]; b.y1 = s[1]; b.x2 = s[2]; b.y2 = s[3];
	}

	/**
	 * UI thread: "forwardzone sidezone" line, then "name x1 y1 x2 y2 hidden aspect" per old layout
	 * button and "x1 y1 x2 y2" per engine menu button
	 */
	public void setEngineState(String text) {
		ArrayList<float[]> list = new ArrayList<>();
		HashMap<String, float[]> old = new HashMap<>();
		String[] lines = text.split("\n");
		try {
			for (int i = 1; i < lines.length; i++) {
				String[] t = lines[i].split("\t");
				if (t.length == 7) {
					float[] r = new float[6];
					for (int k = 0; k < 6; k++) r[k] = Float.parseFloat(t[k + 1]);
					old.put(alias(t[0]), r);
					continue;
				}
				if (t.length != 4) continue;
				list.add(new float[] { Float.parseFloat(t[0]), Float.parseFloat(t[1]),
						Float.parseFloat(t[2]), Float.parseFloat(t[3]) });
			}
		} catch (RuntimeException e) {
			return;
		}
		menus.clear();
		menus.addAll(list);
		applyOldLayout(old);
		updateGestureExclusion();
		invalidate();
	}

	/** engine thread: console commands to run, one per line, or null */
	public String takeCommands() {
		StringBuilder s = null;
		for (String c; (c = commands.poll()) != null; ) {
			if (s == null) s = new StringBuilder();
			s.append(c).append('\n');
		}
		return s == null ? null : s.toString();
	}

	/** engine thread: forward, side, look x, look y */
	public synchronized float[] takeMove() {
		float[] m = { forward, side, lookX, lookY };
		lookX = lookY = 0;
		return m;
	}

	public void releaseAll() {
		for (int i = 0; i < fingers.size(); i++) {
			Finger f = fingers.valueAt(i);
			up(fingers.keyAt(i), f, f.x, f.y);
		}
		fingers.clear();
		synchronized (this) { side = forward = lookX = lookY = 0; }
		editing = false;
		selected = null;
		invalidate();
	}

	private boolean visible(Btn b) {
		switch (b.name) {
			case "say": case "say2": case "say_up": case "say_down": return chatOpen;
			case "flight": case "nightvision": return lightOpen;
			case "plus_nvg": case "minus_nvg": return lightOpen && nvgOpen;
			default: return prefs.getBoolean(b.name + ".show", b.shown);
		}
	}

	/** true if the button can be shown or hidden in the editor (the others open from chat/light) */
	private static boolean toggleable(Btn b) {
		return !b.name.startsWith("say") && !b.name.equals("flight")
				&& !b.name.equals("nightvision") && !b.name.endsWith("_nvg");
	}

	private RectF bounds(Btn b) {
		float w = getWidth(), h = getHeight();
		float bw = (b.x2 - b.x1) * w, bh = (b.y2 - b.y1) * h;
		if (b == move) {
			float r = h * .12f;
			rect.set(b.cx * w - r * b.sw, b.cy * h - r * b.sh, b.cx * w + r * b.sw, b.cy * h + r * b.sh);
			return rect;
		}
		if (b.aspect > 0) bh = bw * b.aspect;
		// built-in rects are not square: keep the art unstretched until a size is chosen
		if (!b.old) bw = Math.min(bw, bh);
		bw *= b.sw;
		bh *= b.sh;
		float cy = b.cy * h;
		if (b.aspect > 0 && !prefs.contains(b.name + ".y"))
			cy = b.y1 * h + (b.x2 - b.x1) * w * b.aspect / 2;
		rect.set(b.cx * w - bw / 2, cy - bh / 2, b.cx * w + bw / 2, cy + bh / 2);
		return rect;
	}

	private boolean onMenu(float x, float y) {
		// menu rects are fractions of the game surface, not of the screen
		float fx = x / getWidth(), fy = y / getHeight();
		if (game != null && game.getWidth() > 0 && game.getHeight() > 0) {
			game.getLocationOnScreen(gameAt);
			getLocationOnScreen(viewAt);
			fx = (x + viewAt[0] - gameAt[0]) / game.getWidth();
			fy = (y + viewAt[1] - gameAt[1]) / game.getHeight();
		}
		for (float[] m : menus)
			if (fx >= m[0] && fx <= m[2] && fy >= m[1] && fy <= m[3]) return true;
		return false;
	}

	private Btn find(float x, float y) {
		for (int i = buttons.length - 1; i >= 0; i--) {
			Btn b = buttons[i];
			if ((editing || visible(b)) && bounds(b).contains(x, y)) return b;
		}
		return null;
	}

	private float editX() { return getWidth() * .5f; }
	private float editY() { return getHeight() * .06f; }

	private static final String[] TOOLS = { "W -", "W +", "H -", "H +", "FADE -", "FADE +", "SHOW/HIDE", "RESET" };

	private float toolX(int i) { return getWidth() * (.08f + .12f * i); }

	private void send(Finger f, int id, int action, float x, float y, float pressure) {
		int[] at = new int[2];
		getLocationOnScreen(at);
		pass.send(f.device, id, action, at[0] + x, at[1] + y, pressure);
	}

	private void down(int device, int id, float x, float y, float pressure) {
		Finger f = new Finger();
		f.x = x; f.y = y; f.device = device;

		if (!editing && onMenu(x, y)) { // engine menus sit above our controls
			f.pass = true;
			fingers.put(id, f);
			send(f, id, MotionEvent.ACTION_DOWN, x, y, pressure);
			return;
		}

		float unit = getHeight() * .06f;
		if (Math.abs(x - editX()) < unit && Math.abs(y - editY()) < unit) {
			boolean on = !editing;
			releaseAll();
			editing = on;
			return;
		}

		if (editing) {
			for (int i = 0; i < TOOLS.length; i++) {
				if (Math.abs(x - toolX(i)) < getHeight() * .07f && Math.abs(y - getHeight() * .3f) < getHeight() * .07f) {
					tool(i);
					return;
				}
			}
			f.btn = find(x, y);
			if (f.btn == null && bounds(move).contains(x, y)) f.btn = move;
			if (f.btn != null) selected = f.btn;
			fingers.put(id, f);
			return;
		}

		Btn b = find(x, y);
		if (b != null) {
			f.btn = b;
			f.look = b.cmd.startsWith("+attack"); // aim while firing
			press(b);
		} else if (bounds(move).contains(x, y)) {
			f.stick = true;
			f.ox = bounds(move).centerX();
			f.oy = bounds(move).centerY();
			steer(f, x, y);
		} else {
			f.look = true;
		}
		fingers.put(id, f);
	}

	private void press(Btn b) {
		switch (b.name) {
			case "chat":
				chatOpen = !chatOpen;
				return;
			case "light":
				lightOpen = !lightOpen;
				if (!lightOpen) nvgOpen = false;
				return;
			case "say": case "say2":
				chatOpen = false;
				break;
			case "nightvision":
				nvgOpen = !nvgOpen;
				break;
		}
		commands.add(b.cmd);
	}

	private void tool(int i) {
		if (i == 4 || i == 5) {
			alpha = Math.max(0, Math.min(255, alpha + (i == 4 ? -26 : 26)));
			prefs.edit().putInt("alpha", alpha).apply();
		} else if (i == 7) { // back to the old layout
			prefs.edit().clear().apply();
			alpha = 110;
			for (Btn b : buttons) place(b);
			place(move);
		} else if (selected != null && i == 6) {
			if (selected != move && toggleable(selected))
				prefs.edit().putBoolean(selected.name + ".show", !visible(selected)).apply();
		} else if (selected != null && i < 4) {
			float k = i % 2 == 0 ? 1 / 1.1f : 1.1f;
			if (i < 2) selected.sw = clampSize(selected.sw * k);
			else selected.sh = clampSize(selected.sh * k);
			prefs.edit().putFloat(selected.name + ".sw", selected.sw)
					.putFloat(selected.name + ".sh", selected.sh).apply();
		}
	}

	private static float clampSize(float v) {
		return Math.max(.3f, Math.min(4, v));
	}

	/** eight directions at full speed, nothing in the middle: the same as the W A S D keys */
	private void steer(Finger f, float x, float y) {
		float dx = x - f.ox, dy = f.oy - y;
		float dead = bounds(move).width() * .11f;
		float newSide = 0, newForward = 0;
		if (dx * dx + dy * dy > dead * dead) {
			// 0 = forward, clockwise in steps of 45 degrees
			int s = (int) Math.round(Math.atan2(dx, dy) / (Math.PI / 4)) & 7;
			newSide = s == 0 || s == 4 ? 0 : s < 4 ? 1 : -1;
			newForward = s == 2 || s == 6 ? 0 : s == 7 || s < 2 ? 1 : -1;
		}
		synchronized (this) {
			side = newSide;
			forward = newForward;
		}
	}

	/** the joystick, with its thumb under the finger */
	private void drawPad(Canvas c) {
		RectF r = bounds(move);
		float x = r.centerX(), y = r.centerY(), rx = r.width() / 2;
		int a = Math.min(255, 150 * alpha / 110);
		Bitmap bm = textures.get(move.tex);
		paint.setStyle(Paint.Style.FILL);
		paint.setColor(editing && selected == move ? 0xffffb000 : 0xffffffff);
		paint.setAlpha(a);
		if (bm != null) c.drawBitmap(bm, null, r, paint);
		else oval(c, x, y, rx, "WASD", editing && selected == move);
		float dx = 0, dy = 0;
		for (int i = 0; i < fingers.size(); i++) {
			Finger f = fingers.valueAt(i);
			if (f.stick) { dx = f.x - f.ox; dy = f.y - f.oy; }
		}
		float len = (float) Math.hypot(dx, dy);
		if (len > rx) { dx *= rx / len; dy *= rx / len; }
		Bitmap thumb = textures.get("gfx/touch/stick_thumb");
		float t = rx * .45f;
		rect.set(x + dx - t, y + dy - t, x + dx + t, y + dy + t);
		if (thumb != null) c.drawBitmap(thumb, null, rect, paint);
		else c.drawCircle(x + dx, y + dy, t, paint);
	}

	private void move(int id, Finger f, float x, float y, float pressure) {
		if (f.pass) {
			send(f, id, MotionEvent.ACTION_MOVE, x, y, pressure);
		} else if (editing) {
			if (f.btn != null && (x != f.x || y != f.y)) {
				f.btn.cx = Math.max(0, Math.min(1, x / getWidth()));
				f.btn.cy = Math.max(0, Math.min(1, y / getHeight()));
				prefs.edit().putFloat(f.btn.name + ".x", f.btn.cx).putFloat(f.btn.name + ".y", f.btn.cy).apply();
			}
		} else if (f.stick) {
			steer(f, x, y);
		} else if (f.look) {
			synchronized (this) {
				lookX += (x - f.x) / getWidth();
				lookY += (y - f.y) / getWidth(); // width too: see Touch_Cs16Look
			}
		}
		f.x = x; f.y = y;
	}

	private void up(int id, Finger f, float x, float y) {
		if (f.pass) send(f, id, MotionEvent.ACTION_UP, x, y, 0);
		else if (f.stick) synchronized (this) { side = forward = 0; }
		else if (f.btn != null && !editing && f.btn.cmd.startsWith("+")) commands.add("-" + f.btn.cmd.substring(1));
	}

	@Override
	public boolean onTouchEvent(MotionEvent e) {
		int a = e.getActionMasked(), i = e.getActionIndex();
		if (a == MotionEvent.ACTION_DOWN || a == MotionEvent.ACTION_POINTER_DOWN) {
			int dev = e.getDeviceId();
			if (dev < 0) dev -= 1; // same as SDL
			down(dev, e.getPointerId(i), e.getX(i), e.getY(i), e.getPressure(i));
		} else if (a == MotionEvent.ACTION_MOVE) {
			for (int p = 0; p < e.getPointerCount(); p++) {
				Finger f = fingers.get(e.getPointerId(p));
				if (f != null) move(e.getPointerId(p), f, e.getX(p), e.getY(p), e.getPressure(p));
			}
		} else if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_POINTER_UP) {
			Finger f = fingers.get(e.getPointerId(i));
			if (f != null) {
				up(e.getPointerId(i), f, e.getX(i), e.getY(i));
				fingers.remove(e.getPointerId(i));
			}
		} else if (a == MotionEvent.ACTION_CANCEL) {
			boolean was = editing;
			releaseAll();
			editing = was;
		}
		// the editor can move, resize or hide the edge buttons
		if (a == MotionEvent.ACTION_UP) updateGestureExclusion();
		invalidate();
		return true;
	}

	private void oval(Canvas c, float x, float y, float r, String label, boolean on) {
		paint.setStyle(Paint.Style.FILL);
		paint.setColor(on ? 0xffffb000 : 0xff000000);
		paint.setAlpha(alpha / 2);
		c.drawCircle(x, y, r, paint);
		paint.setColor(0xffffffff);
		paint.setAlpha(alpha);
		paint.setTextAlign(Paint.Align.CENTER);
		paint.setTextSize(Math.min(r * .4f, getHeight() * .03f));
		c.drawText(label, x, y + paint.getTextSize() * .35f, paint);
	}

	@Override
	protected void onDraw(Canvas c) {
		float h = getHeight();
		drawPad(c);
		for (Btn b : buttons) {
			boolean shown = visible(b);
			if (!shown && !editing) continue;
			RectF r = bounds(b);
			if (!editing && onMenu(r.centerX(), r.centerY())) continue; // covered by a menu
			boolean on = editing && b == selected;
			Bitmap bm = textures.get(b.tex);
			if (bm == null) {
				oval(c, r.centerX(), r.centerY(), r.height() / 2, b.name.toUpperCase(), on);
				continue;
			}
			int a = Math.min(255, 150 * alpha / 110);
			paint.setColorFilter(on ? new android.graphics.LightingColorFilter(0xffb000, 0) : null);
			paint.setColor(0xffffffff);
			paint.setAlpha(shown ? a : a / 3); // hidden buttons are faint in the editor
			c.drawBitmap(bm, null, r, paint);
			paint.setColorFilter(null);
		}
		// EDIT and the tools stay visible even at zero opacity
		int user = alpha;
		alpha = Math.max(alpha, editing ? 200 : 40);
		oval(c, editX(), editY(), h * .05f, editing ? "DONE" : "EDIT", editing);
		if (editing) {
			for (int i = 0; i < TOOLS.length; i++)
				oval(c, toolX(i), h * .3f, h * .07f, TOOLS[i], false);
			if (selected != null) {
				RectF r = bounds(selected);
				String size = selected.name + "  " + Math.round(r.width()) + " x " + Math.round(r.height());
				paint.setColor(0xffffffff);
				paint.setTextAlign(Paint.Align.CENTER);
				paint.setTextSize(h * .035f);
				c.drawText(size, getWidth() * .5f, h * .43f, paint);
			}
		}
		alpha = user;
	}

	// Keep the Android back gesture off the buttons next to the side edges only. Excluding
	// the whole view blocks it everywhere (immersive mode has no size limit on exclusions),
	// so back could never open the pause menu.
	private void updateGestureExclusion() {
		if (Build.VERSION.SDK_INT < 29 || getWidth() <= 0 || getHeight() <= 0) return;
		float edge = 48 * getResources().getDisplayMetrics().density;
		ArrayList<Rect> list = new ArrayList<>();
		for (Btn b : buttons) {
			if (!visible(b)) continue;
			RectF r = bounds(b);
			if (r.left >= edge && r.right <= getWidth() - edge) continue;
			Rect out = new Rect();
			r.roundOut(out);
			list.add(out);
		}
		setSystemGestureExclusionRects(list);
	}

	@Override
	protected void onLayout(boolean changed, int l, int t, int r, int b) {
		super.onLayout(changed, l, t, r, b);
		updateGestureExclusion();
	}
}
