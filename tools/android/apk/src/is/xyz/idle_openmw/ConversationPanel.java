package is.xyz.idle_openmw;

import android.content.Context;
import android.graphics.Typeface;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONException;
import org.json.JSONObject;

import java.util.List;

/**
 * The TALK view: while the engine's Dialogue window is open this takes the place of the orders panel.
 *
 *   +--------------------------------+---------+
 *   |  ====<> ARRILLE <>====         | portrait|
 *   |  [ parchment scroll: the line ]|         |
 *   |  [Barter] [Repair]  (gold tiles)|         |
 *   |  TOPICS   (blue links, dark well)|        |
 *   |  [ Goodbye ]                   |         |
 *   +--------------------------------+---------+
 *
 * The PortraitCard beside it is the player's, kept in {@link AppUi} (it stays on screen throughout, so
 * the character's condition is never hidden while talking).
 *
 * This view only draws and reports taps; what a conversation IS lives in the mod
 * (scripts/idle/conversation.lua). A topic tap sends {"command":"topic","topic":...}, Goodbye sends
 * {"command":"goodbye"}. When the engine build cannot select a topic (patch 0007 not applied) the
 * payload says wired=false and this view says so rather than pretending the tap did something.
 */
final class ConversationPanel extends LinearLayout {

    interface Host {
        void send(String json);

        void say(String line);
    }

    private final Host host;
    private final TitleBar npc;
    private final TextView speech;
    private final ScrollView speechScroll;
    private final LinearLayout services;
    private final TextView topicsNote;
    private final LinearLayout topicList;
    private final ScrollView topicScroll;
    private String shownKey = "";
    private boolean announced;

    ConversationPanel(Context context, Host host) {
        super(context);
        this.host = host;
        setOrientation(VERTICAL);
        setBackgroundDrawable(new Ornament.Frame(context, Ornament.PLATE));
        setPadding(HudKit.dp(context, 14), HudKit.dp(context, 12), HudKit.dp(context, 14),
                HudKit.dp(context, 10));

        // As in the game: whoever you are talking to is the window's title.
        npc = new TitleBar(context, "", 17f);
        addView(npc, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                0, 0, 0, 7));

        // the NPC's line, on the parchment scroll, in dark ink
        speechScroll = new ScrollView(context);
        speechScroll.setBackgroundDrawable(new Ornament.Frame(context, Ornament.SCROLL));
        speechScroll.setPadding(HudKit.dp(context, 12), HudKit.dp(context, 9),
                HudKit.dp(context, 12), HudKit.dp(context, 9));
        speechScroll.setClipToPadding(true);
        fadeEdges(speechScroll);
        speech = HudKit.text(context, "", Palette.INK, 14f, Typeface.NORMAL);
        speech.setLineSpacing(HudKit.dp(context, 2.5f), 1f);
        speechScroll.addView(speech);
        addView(speechScroll, HudKit.linear(HudKit.MATCH, 0, 1.2f));

        services = new LinearLayout(context);
        services.setOrientation(VERTICAL);
        addView(services, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                0, 4, 0, 0));

        LinearLayout head = new LinearLayout(context);
        head.setOrientation(HORIZONTAL);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.addView(HudKit.label(context, "Topics", Palette.GOLD));
        topicsNote = HudKit.text(context, "", Palette.AMBER, 10f, Typeface.ITALIC);
        head.addView(topicsNote, HudKit.margins(HudKit.linear(HudKit.WRAP, HudKit.WRAP, 0f),
                context, 8, 0, 0, 0));
        head.addView(new Divider(context, Palette.GILT), HudKit.margins(
                HudKit.linear(0, HudKit.WRAP, 1f), context, 10, 0, 0, 0));
        addView(head, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context,
                0, 7, 0, 3));

        topicScroll = new ScrollView(context);
        topicScroll.setBackgroundDrawable(new Ornament.Frame(context, Ornament.WELL));
        topicList = new LinearLayout(context);
        topicList.setOrientation(VERTICAL);
        int rim = HudKit.dp(context, 2);
        topicScroll.setPadding(rim, rim, rim, rim);
        fadeEdges(topicScroll);
        topicScroll.addView(topicList);
        addView(topicScroll, HudKit.linear(HudKit.MATCH, 0, 1.3f));

        TextView goodbye = HudKit.plate(context, "Goodbye", new Runnable() {
            @Override
            public void run() {
                ConversationPanel.this.host.send("{\"command\":\"goodbye\"}");
                ConversationPanel.this.host.say("You take your leave.");
            }
        });
        goodbye.setTextSize(15f);
        goodbye.setTextColor(Palette.PARCHMENT);
        addView(goodbye, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.dp(context, 44), 0f),
                context, 0, 7, 0, 0));
    }

    /** More text above or below fades out instead of being cut through the middle of a line. */
    private static void fadeEdges(ScrollView scroll) {
        scroll.setVerticalFadingEdgeEnabled(true);
        scroll.setFadingEdgeLength(HudKit.dp(scroll.getContext(), 22));
    }

    /** Draw the conversation from a state; call with convActive=false to reset the announcement. */
    void bind(Bridge.State state) {
        if (!state.convActive) {
            announced = false;
            return;
        }
        if (!announced) {
            // Tell the mod the app is showing this view, so it holds the Dialogue window open.
            announced = true;
            host.send("{\"command\":\"converse\"}");
        }
        npc.setTitle(state.convNpc.isEmpty() ? "Someone" : state.convNpc);
        String line = state.convText.isEmpty() ? "..." : state.convText;
        if (!state.convPending.isEmpty()) {
            line += "\n\u2014 You ask about \u201C" + state.convPending + "\u201D";
        }
        if (!line.contentEquals(speech.getText())) {
            speech.setText(line);
            speechScroll.scrollTo(0, 0);
        }
        topicsNote.setText(state.convWired ? "" : "preview: topics not wired");

        String key = state.convServices.toString() + state.convTopics.size() + state.convWired;
        for (String[] topic : state.convTopics) {
            key += topic[0] + topic[1];
        }
        if (!key.equals(shownKey)) {
            shownKey = key;
            fillServices(state.convServices);
            fillTopics(state.convTopics);
        }
    }

    private void fillServices(List<String> names) {
        services.removeAllViews();
        services.setVisibility(names.isEmpty() ? GONE : VISIBLE);
        // Three to a row at equal width: a long list wraps instead of running off the panel.
        LinearLayout row = null;
        int inRow = 0;
        for (final String name : names) {
            if (row == null || inRow == 3) {
                row = new LinearLayout(getContext());
                services.addView(row, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f),
                        getContext(), -3, 3, -3, 0));
                inRow = 0;
            }
            inRow++;
            TextView tile = HudKit.plate(getContext(), name, new Runnable() {
                @Override
                public void run() {
                    sendTopic(name);
                }
            });
            tile.setTextColor(Palette.GOLD_BRIGHT);
            tile.setTextSize(13f);
            row.addView(tile, HudKit.margins(HudKit.linear(0,
                    HudKit.dp(getContext(), 40), 1f), getContext(), 3, 0, 3, 0));
        }
    }

    private void fillTopics(List<String[]> topics) {
        topicList.removeAllViews();
        Context context = getContext();
        if (topics.isEmpty()) {
            topicList.addView(HudKit.text(context, "Nothing to ask about yet.", Palette.TAN, 12f,
                    Typeface.ITALIC), HudKit.margins(HudKit.linear(HudKit.WRAP, HudKit.WRAP, 0f),
                    context, 10, 10, 10, 10));
            return;
        }
        for (final String[] topic : topics) {
            boolean seen = "1".equals(topic[1]);
            final TextView row = HudKit.text(context, topic[0], seen ? Palette.TOPIC_SEEN
                    : Palette.TOPIC, 15f, Typeface.NORMAL);
            row.setPadding(HudKit.dp(context, 12), HudKit.dp(context, 10), HudKit.dp(context, 12),
                    HudKit.dp(context, 10));
            row.setClickable(true);
            row.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View view) {
                    sendTopic(topic[0]);
                }
            });
            // a gold wash while the finger is down: the same feedback the order tiles give
            row.setOnTouchListener(new View.OnTouchListener() {
                @Override
                public boolean onTouch(View view, MotionEvent event) {
                    int action = event.getActionMasked();
                    if (action == MotionEvent.ACTION_DOWN) {
                        view.setBackgroundColor(Palette.withAlpha(Palette.GOLD, 60));
                    } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                        view.setBackgroundColor(0);
                    }
                    return false;
                }
            });
            topicList.addView(row, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));
            View hair = new View(context);
            hair.setBackgroundColor(Palette.withAlpha(Palette.GOLD_DIM, 70));
            topicList.addView(hair, HudKit.linear(HudKit.MATCH, 1, 0f));
        }
    }

    private void sendTopic(String name) {
        try {
            host.send(new JSONObject().put("command", "topic").put("topic", name).toString());
        } catch (JSONException e) {
            return;
        }
        host.say("You ask about " + name + ".");
    }
}
