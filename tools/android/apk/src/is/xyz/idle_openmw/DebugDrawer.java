package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.ArrayDeque;

/**
 * The debug HUD: one quiet line at the very bottom, tap to open.
 *
 * Closed it says only what you need to trust the pipe ("LIVE · 287 B · world · auto"). Open it shows
 * the engine-state summary and the rolling log, which is what a failed engine start leaves behind --
 * so a line mentioning a failure or crash opens the drawer by itself, once, rather than hiding the
 * one thing you came to read.
 */
final class DebugDrawer extends LinearLayout {

    private static final int LOG_LINES = 8;

    /** Drawn only while open: closed, this is a footnote on the page, not another panel. */
    private final Ornament.Frame well;
    private final TextView header;
    private final TextView body;
    private final ArrayDeque<String> lines = new ArrayDeque<>();
    private String summary = "no state yet";
    private String dump = "";
    private boolean open;
    private boolean autoOpened;

    DebugDrawer(Context context) {
        super(context);
        setOrientation(VERTICAL);
        well = new Ornament.Frame(context, Ornament.WELL);

        header = HudKit.text(context, "", Palette.PARCHMENT, 10f, Typeface.BOLD);
        header.setLetterSpacing(0.08f);
        header.setSingleLine(true);
        header.setGravity(android.view.Gravity.CENTER);
        header.setPadding(HudKit.dp(context, 10), HudKit.dp(context, 5), HudKit.dp(context, 10),
                HudKit.dp(context, 5));
        header.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                toggle();
            }
        });
        addView(header);

        body = HudKit.text(context, "", Palette.PARCHMENT, 9f, Typeface.NORMAL);
        body.setTypeface(Typeface.MONOSPACE);
        body.setLineSpacing(HudKit.dp(context, 1), 1f);
        body.setPadding(HudKit.dp(context, 10), 0, HudKit.dp(context, 10), HudKit.dp(context, 8));
        body.setVisibility(View.GONE);
        addView(body);
        refresh();
    }

    void toggle() {
        open = !open;
        refresh();
    }

    void setSummary(String text, String stateDump) {
        summary = text;
        dump = stateDump == null ? "" : stateDump;
        refresh();
    }

    void log(String line) {
        lines.addLast(line);
        while (lines.size() > LOG_LINES) {
            lines.removeFirst();
        }
        String lower = line.toLowerCase();
        if (!autoOpened && (lower.contains("fail") || lower.contains("threw")
                || lower.contains("crash") || lower.contains("error"))) {
            autoOpened = true;
            open = true;
        }
        refresh();
    }

    private void refresh() {
        setBackgroundDrawable(open ? well : null);
        header.setText((open ? "\u25BE " : "\u25B8 ") + "DEBUG   " + summary);
        body.setVisibility(open ? View.VISIBLE : View.GONE);
        if (!open) {
            return;
        }
        StringBuilder sb = new StringBuilder();
        if (!dump.isEmpty()) {
            sb.append(dump);
        }
        for (String line : lines) {
            if (sb.length() > 0) {
                sb.append('\n');
            }
            sb.append(line);
        }
        body.setText(sb.length() == 0 ? "(no log lines yet)" : sb.toString());
    }
}
