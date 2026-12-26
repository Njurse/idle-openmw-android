package is.xyz.idle_openmw;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.widget.LinearLayout;
import android.widget.TextView;

/**
 * The last few things that happened, newest brightest -- the "check back and see what they did" line
 * of an idle game. Repeats are dropped, so a heartbeat re-sending the same message does not scroll
 * real events away. A new line arrives with a brief gold flash behind it.
 */
final class ActivityTicker extends LinearLayout {

    private static final int LINES = 3;
    private final TextView[] rows = new TextView[LINES];
    private final String[] entries = new String[LINES];
    private final String[] levels = new String[LINES];
    /** The last feed shown, so a heartbeat re-sending the same feed does not redraw it. */
    private String feedKey = "";
    private final Paint flashPaint = new Paint();
    private ValueAnimator flashFade;
    private float flash;
    private String newestShown;

    ActivityTicker(Context context) {
        super(context);
        setOrientation(VERTICAL);
        setBackgroundDrawable(new Ornament.Frame(context, Ornament.WELL));
        setPadding(HudKit.dp(context, 10), HudKit.dp(context, 6), HudKit.dp(context, 10),
                HudKit.dp(context, 6));
        for (int i = 0; i < LINES; i++) {
            rows[i] = HudKit.text(context, "", Palette.TAN, 12f, Typeface.NORMAL);
            rows[i].setSingleLine(true);
            rows[i].setEllipsize(android.text.TextUtils.TruncateAt.END);
            addView(rows[i], HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                    0, i == 0 ? 0 : 2, 0, 0));
        }
        render();
    }

    /** Newest entry goes on the bottom row. */
    void push(String message) {
        push(message, "info");
    }

    private void push(String message, String level) {
        if (message == null || message.isEmpty() || message.equals(entries[LINES - 1])) {
            return;
        }
        for (int i = 0; i < LINES - 1; i++) {
            entries[i] = entries[i + 1];
            levels[i] = levels[i + 1];
        }
        entries[LINES - 1] = message;
        levels[LINES - 1] = level;
        render();
    }

    /**
     * Show the mod's activity feed (scripts/idle/feed.lua): the newest three entries, each a
     * {message, level}. Unchanged feeds are ignored, so the per-heartbeat call is free.
     */
    void setFeed(java.util.List<String[]> feed) {
        if (feed == null || feed.isEmpty()) {
            return;
        }
        StringBuilder key = new StringBuilder();
        for (String[] e : feed) {
            key.append(e[1]).append('\u0001').append(e[0]).append('\u0002');
        }
        if (key.toString().equals(feedKey)) {
            return;
        }
        feedKey = key.toString();
        int first = Math.max(0, feed.size() - LINES);
        for (int i = 0; i < LINES; i++) {
            entries[i] = null;
            levels[i] = null;
        }
        int row = LINES - (feed.size() - first);
        for (int i = first; i < feed.size(); i++, row++) {
            entries[row] = feed.get(i)[0];
            levels[row] = feed.get(i)[1];
        }
        render();
    }

    /** Warnings and danger keep their colour at every age; everything else fades with age. */
    private static int colourFor(String level, boolean newest, int row) {
        if ("bad".equals(level)) {
            return newest ? Palette.HEALTH : Palette.withAlpha(Palette.HEALTH, 215);
        }
        if ("warn".equals(level)) {
            return newest ? Palette.AMBER : Palette.withAlpha(Palette.AMBER, 200);
        }
        return newest ? Palette.PARCHMENT : Palette.withAlpha(Palette.TAN, row == 0 ? 165 : 215);
    }

    private void render() {
        for (int i = 0; i < LINES; i++) {
            boolean newest = i == LINES - 1;
            String e = entries[i];
            // An empty row still holds its place: if the well grew with the feed, the game view
            // above it would be resized each time (and the engine's surface with it).
            boolean show = e != null || newest;
            rows[i].setVisibility(show ? VISIBLE : INVISIBLE);
            rows[i].setText(e == null ? "Nothing yet. Give an order." : "\u25C6  " + e);
            rows[i].setTextColor(colourFor(levels[i], newest, i));
        }
        String newest = entries[LINES - 1];
        if (newest != null && !newest.equals(newestShown)) {
            newestShown = newest;
            startFlash();
        }
    }

    private void startFlash() {
        if (flashFade == null) {
            flashFade = ValueAnimator.ofFloat(1f, 0f);
            flashFade.setDuration(1100);
            flashFade.addUpdateListener(new ValueAnimator.AnimatorUpdateListener() {
                @Override
                public void onAnimationUpdate(ValueAnimator a) {
                    flash = (Float) a.getAnimatedValue();
                    invalidate();
                }
            });
        }
        flashFade.cancel();
        flashFade.start();
    }

    @Override
    protected void onSizeChanged(int w, int h, int oldW, int oldH) {
        flashPaint.setShader(new LinearGradient(0f, 0f, w, 0f, Palette.GOLD_BRIGHT,
                Palette.withAlpha(Palette.GOLD_BRIGHT, 0), Shader.TileMode.CLAMP));
    }

    @Override
    protected void onDetachedFromWindow() {
        if (flashFade != null) {
            flashFade.cancel();
        }
        super.onDetachedFromWindow();
    }

    /** The flash lies behind the newest row, so the words stay readable through it. */
    @Override
    protected void dispatchDraw(Canvas canvas) {
        if (flash > 0f) {
            float edge = HudKit.density(getContext()) * 1.5f;
            TextView row = rows[LINES - 1];
            flashPaint.setAlpha(Math.round(130 * flash));
            canvas.drawRect(edge, row.getTop() - edge, getWidth() - edge, row.getBottom() + edge,
                    flashPaint);
        }
        super.dispatchDraw(canvas);
    }
}
