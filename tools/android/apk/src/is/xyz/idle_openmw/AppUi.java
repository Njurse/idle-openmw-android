package is.xyz.idle_openmw;

import android.app.Activity;
import android.graphics.Insets;
import android.graphics.Typeface;
import android.os.Build;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.NumberFormat;
import java.util.Locale;

/**
 * The app's portrait chrome, assembled from small view classes.
 *
 *   +-------------------------------+
 *   |  the GAME, framed in gold     |  ViewportFrame   (place banner + mode chip)
 *   +-------------------------------+
 *   |  HEALTH  MAGICKA  FATIGUE gold|  StatStrip       (PoolMeter x3)
 *   +-------------------------------+
 *   |  DOING NOW                    |  IntentCard
 *   |  goal / why                   |
 *   |  [ order tiles ]  | portrait  |  OrderDock | PortraitCard
 *   +-------------------------------+
 *   |  what just happened (3 lines) |  ActivityTicker
 *   |  > DEBUG  live . 287 B        |  DebugDrawer
 *   +-------------------------------+
 *
 * This class only composes and routes; each piece owns its own drawing (see docs/hud-design.md for
 * the visual spec the future inventory and journal screens follow). The public API of {@link Shell}
 * is unchanged from the first version, so MainActivity and AppActivity did not have to move.
 *
 * INSETS -- exactly one mechanism owns the status-bar inset, chosen by API level:
 *  - API 30+: the app takes the inset itself (setDecorFitsSystemWindows(false) plus a listener that
 *    pads the root by systemBars|displayCutout). That makes "is the status bar showing?" trackable:
 *    SDL can hide the bars for a fullscreen engine and the chrome then moves to the edges by itself.
 *  - API 24-29: nothing here; the platform insets the content view while the decor fits system
 *    windows. A listener at this level would add a second inset (the classic double inset).
 */
public final class AppUi {

    /**
     * The share of the height the layout hands out by weight (the stat strip, ticker and debug line
     * take their own wrap height first), tuned so the game lands on the TOP THIRD of the screen and
     * the HUD gets the lower two thirds. Measured on a 1080x2400 phone: 0.43 gives ~33% of the screen.
     */
    public static final float VIEWPORT_SHARE = 0.43f;

    /**
     * The twelve orders as (id, label). The IDs are the contract with the mod
     * (scripts/idle/appPayload.lua COMMANDS); the app emits intent, the mod decides what it means.
     * `sneak` is refused by the mod for now and says so in the ticker.
     */
    public static final String[][] COMMANDS = {
            { "wait", "Wait" },
            { "go_town", "Go to Town" },
            { "roam", "Explore" },
            { "talk", "Talk" },
            { "sneak", "Sneak" },
            { "attack", "Attack" },
            { "flee", "Flee" },
            { "rest", "Rest" },
            { "inventory", "Inventory" },
            { "journal", "Journal" },
            { "magic", "Magic" },
            { "map", "Map" },
    };

    /**
     * Typing into the engine's focused native widget (chargen name box, dialog OK). Set by
     * MainActivity only when the engine is loaded; null in the preview, where taps just log.
     */
    public interface EngineKeys {
        void replaceText(String text);
        void enter();
    }

    public static volatile EngineKeys keys;

    /** Where a tapped command goes. An interface, so the preview never has to touch SDL. */
    public interface CommandSink {
        void send(String json);
    }

    private AppUi() {
    }

    /** The pieces of the shell, so a caller can put things into it and update it. */
    public static final class Shell {

        public final ViewGroup root;
        public final ViewportFrame viewport;
        public final StatStrip statStrip;
        public final LinearLayout panel;

        private final IntentCard intent;
        private final OrderDock dock;
        private final ChargenStrip chargen;
        private final ChargenScreen creator;
        private boolean creatorForced;
        private final PortraitCard portrait;
        private final InventoryPanel inventory;
        private final ConversationPanel conversation;
        private final LinearLayout talkRow;
        private final PortraitCard talkPortrait;
        private final ActivityTicker ticker;
        private final DebugDrawer debug;
        private final Activity activity;
        private final CommandSink sink;
        private String stripFor = "";
        private String lastLogShown = "";

        private Shell(final Activity activity, View gameView, CommandSink sink) {
            this.activity = activity;
            this.sink = sink;

            LinearLayout frameRoot = new LinearLayout(activity);
            frameRoot.setOrientation(LinearLayout.VERTICAL);
            // The papyrus is the app's ground: it shows at the edges, behind the system bars.
            frameRoot.setBackgroundDrawable(Palette.Papyrus.scorched(HudKit.density(activity)));
            frameRoot.setWeightSum(100f);
            root = frameRoot;

            viewport = new ViewportFrame(activity);
            frameRoot.addView(viewport, HudKit.margins(
                    HudKit.linear(HudKit.MATCH, 0, VIEWPORT_SHARE * 100f), activity, 8, 6, 8, 0));
            if (gameView != null) {
                viewport.setGameView(gameView);
            }

            statStrip = new StatStrip(activity);
            frameRoot.addView(statStrip, HudKit.margins(
                    HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), activity, 8, 6, 8, 0));

            // --- the orders panel ---
            panel = new LinearLayout(activity);
            panel.setOrientation(LinearLayout.VERTICAL);
            panel.setBackgroundDrawable(new Ornament.Frame(activity, Ornament.PLATE));
            panel.setPadding(HudKit.dp(activity, 14), HudKit.dp(activity, 12),
                    HudKit.dp(activity, 14), HudKit.dp(activity, 10));
            frameRoot.addView(panel, HudKit.margins(
                    HudKit.linear(HudKit.MATCH, 0, (1f - VIEWPORT_SHARE) * 100f), activity,
                    8, 6, 8, 0));

            // The inventory takes the orders panel's place (and size) while it is open.
            inventory = new InventoryPanel(activity, new InventoryPanel.Host() {
                @Override
                public void send(String json) {
                    if (Shell.this.sink != null) {
                        Shell.this.sink.send(json);
                    }
                }

                @Override
                public void say(String line) {
                    Shell.this.ticker.push(line);
                }

                @Override
                public void close() {
                    showInventory(false);
                }
            });
            inventory.setVisibility(View.GONE);
            frameRoot.addView(inventory, HudKit.margins(
                    HudKit.linear(HudKit.MATCH, 0, (1f - VIEWPORT_SHARE) * 100f), activity,
                    8, 6, 8, 0));

            // The conversation takes the orders panel's place (and size) while the engine's Dialogue
            // window is open: the NPC, their line, the topics, Goodbye -- and the player's portrait.
            talkRow = new LinearLayout(activity);
            talkRow.setOrientation(LinearLayout.HORIZONTAL);
            conversation = new ConversationPanel(activity, new ConversationPanel.Host() {
                @Override
                public void send(String json) {
                    if (Shell.this.sink != null) {
                        Shell.this.sink.send(json);
                    }
                }

                @Override
                public void say(String line) {
                    Shell.this.ticker.push(line);
                }
            });
            talkRow.addView(conversation, HudKit.linear(0, HudKit.MATCH, 3.75f));
            talkPortrait = new PortraitCard(activity);
            talkRow.addView(talkPortrait, HudKit.margins(HudKit.linear(0, HudKit.MATCH, 1.05f),
                    activity, 6, 0, 0, 0));
            talkRow.setVisibility(View.GONE);
            frameRoot.addView(talkRow, HudKit.margins(
                    HudKit.linear(HudKit.MATCH, 0, (1f - VIEWPORT_SHARE) * 100f), activity,
                    8, 6, 8, 0));

            // Character creation takes the orders panel's place while the character is being made
            // (docs/chargen.md): the app's own Morrowind-styled screen, not the engine's dialogs.
            creator = new ChargenScreen(activity, new ChargenScreen.Host() {
                @Override
                public void send(String json) {
                    creatorForced = false;
                    if (Shell.this.sink != null) {
                        Shell.this.sink.send(json);
                    }
                }

                @Override
                public void say(String line) {
                    Shell.this.ticker.push(line);
                }
            });
            creator.setVisibility(View.GONE);
            frameRoot.addView(creator, HudKit.margins(
                    HudKit.linear(HudKit.MATCH, 0, (1f - VIEWPORT_SHARE) * 100f), activity,
                    8, 6, 8, 0));

            intent = new IntentCard(activity);
            panel.addView(intent, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));

            LinearLayout body = new LinearLayout(activity);
            body.setOrientation(LinearLayout.HORIZONTAL);
            panel.addView(body, HudKit.margins(HudKit.linear(HudKit.MATCH, 0, 1f), activity,
                    -3, 8, -3, 0));

            dock = new OrderDock(activity, COMMANDS, 3, new OrderDock.Listener() {
                @Override
                public void onOrder(String id, String label) {
                    onCommandTap(id, label);
                }
            });
            body.addView(dock, HudKit.linear(0, HudKit.MATCH, 2.7f));

            chargen = new ChargenStrip(activity, new ChargenStrip.Said() {
                @Override
                public void said(String message) {
                    Shell.this.ticker.push(message);
                }
            });
            chargen.setVisibility(View.GONE);
            body.addView(chargen, HudKit.linear(0, HudKit.MATCH, 2.7f));

            portrait = new PortraitCard(activity);
            body.addView(portrait, HudKit.margins(HudKit.linear(0, HudKit.MATCH, 1.05f), activity,
                    6, 3.5f, 3.5f, 3.5f));

            ticker = new ActivityTicker(activity);
            frameRoot.addView(ticker, HudKit.margins(
                    HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), activity, 8, 6, 8, 0));

            debug = new DebugDrawer(activity);
            frameRoot.addView(debug, HudKit.margins(
                    HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), activity, 8, 6, 8, 6));

            applyWindowPolicy(activity, frameRoot);
        }

        /** A command was tapped: tell the engine (if there is one) and say so on screen. */
        private void onCommandTap(String id, String label) {
            // The inventory is the app's own screen: nothing to ask the engine, so no command goes out.
            if ("inventory".equals(id)) {
                showInventory(true);
                return;
            }
            // JSON by hand: one fixed token, no user text, so an org.json object is not worth it.
            String json = "{\"command\":\"" + id + "\"}";
            if (sink != null) {
                sink.send(json);
            }
            // Always visible, engine or not: a button that does nothing visible would be
            // indistinguishable from a broken one, and the preview has no engine.
            ticker.push("Order given: " + label);
        }

        /** Slide the inventory over the order panel (and dim the game), or put the orders back. */
        public void showInventory(boolean open) {
            if (open == (inventory.getVisibility() == View.VISIBLE)) {
                return;
            }
            panel.setVisibility(open ? View.GONE : View.VISIBLE);
            inventory.setVisibility(open ? View.VISIBLE : View.GONE);
            viewport.setDimmed(open);
            if (open) {
                inventory.setAlpha(0f);
                inventory.setTranslationY(HudKit.dp(activity, 28));
                inventory.animate().alpha(1f).translationY(0f).setDuration(200).start();
            }
        }

        /** Swap the orders panel for the conversation (or back). The inventory yields to a conversation. */
        private void showConversation(boolean open) {
            if (open == (talkRow.getVisibility() == View.VISIBLE)) {
                return;
            }
            if (open) {
                showInventory(false);
            }
            panel.setVisibility(open ? View.GONE : View.VISIBLE);
            talkRow.setVisibility(open ? View.VISIBLE : View.GONE);
            if (open) {
                talkRow.setAlpha(0f);
                talkRow.setTranslationY(HudKit.dp(activity, 28));
                talkRow.animate().alpha(1f).translationY(0f).setDuration(220).start();
            }
        }

        /** Show or hide character creation. `forced` keeps it up without an engine (the preview). */
        public void showCreator(boolean open, boolean forced) {
            creatorForced = open && forced;
            applyCreator(open);
        }

        private void applyCreator(boolean open) {
            if (open == (creator.getVisibility() == View.VISIBLE)) {
                return;
            }
            if (open) {
                showInventory(false);
            }
            panel.setVisibility(open ? View.GONE : View.VISIBLE);
            creator.setVisibility(open ? View.VISIBLE : View.GONE);
            viewport.setDimmed(false);
        }

        /** The back button: closes the inventory when it is open. True when it handled the press. */
        public boolean handleBack() {
            if (talkRow.getVisibility() == View.VISIBLE) {
                // back is Goodbye: leaving the screen must not leave the Dialogue window held open
                if (sink != null) {
                    sink.send("{\"command\":\"goodbye\"}");
                }
                return true;
            }
            if (inventory.getVisibility() == View.VISIBLE) {
                showInventory(false);
                return true;
            }
            return false;
        }

        /** Put the game (or its stand-in) into the viewport, replacing anything already there. */
        public void setGameView(View game) {
            if (game != null) {
                viewport.setGameView(game);
            }
        }

        /** Show the "no engine in this build" card explicitly rather than an empty frame. */
        public void setPlaceholder(String message) {
            viewport.setPlaceholder(message);
        }

        /** The viewport's place banner -- `world`, `cell.current` (docs/app-ui.md). */
        public void setCaption(String text) {
            viewport.setCaption(text);
        }

        /** The director's current goal, with the reason line it reports. */
        public void setGoal(String goal, String reason) {
            intent.set(goal, reason);
            dock.setActiveGoal(goal);
        }

        /** Pool fractions, 0..1. Out-of-range values are clamped by the meters themselves. */
        public void setPools(float health, float magicka, float fatigue) {
            statStrip.setPools(health, magicka, fatigue);
        }

        /** Gold and level as one line (kept for callers that only have text). */
        public void setGold(String text) {
            statStrip.setPurse(text == null ? "--" : text, "");
        }

        /** The debug drawer's closed-state line: build identity, engine state, hints. */
        public void setFooter(String text) {
            debug.setSummary(text == null ? "" : text, "");
        }

        /** Append one line to the debug log. Safe from any thread. */
        public void log(final String line) {
            if (line == null) {
                return;
            }
            activity.runOnUiThread(new Runnable() {
                @Override
                public void run() {
                    debug.log(line);
                }
            });
        }

        /** Extra content for the orders panel, above the grid. */
        public void addPanelBody(View view) {
            panel.addView(view, 1);
        }

        /**
         * Draw an engine state. This is the view's job, not the bridge's: Bridge holds the model and
         * knows nothing about widgets, which keeps "what the engine said" testable apart from "how
         * it looks".
         */
        public void applyState(Bridge.State state) {
            if (state == null) {
                return;
            }
            adaptStrip(state);
            if (!state.inChargen()) {
                setGoal(state.goal, state.reason);
            }
            viewport.setCaption(state.caption);
            viewport.setMode(state.mode);
            inventory.setModel(state.inventory, state.carried, state.capacity, state.goldAmount);
            statStrip.setPools(state.health, state.magicka, state.fatigue);
            statStrip.setPurse(
                    state.goldAmount >= 0
                            ? NumberFormat.getIntegerInstance(Locale.US).format(state.goldAmount)
                                    + " gold"
                            : "-- gold",
                    state.level >= 0 ? "level " + state.level : "level --");
            portrait.setCharacter(state.playerName,
                    state.level >= 0 ? "lvl " + state.level : "");
            portrait.setHealth(state.health);
            talkPortrait.setCharacter(state.playerName,
                    state.level >= 0 ? "lvl " + state.level : "");
            talkPortrait.setHealth(state.health);
            conversation.bind(state);
            showConversation(state.convActive);
            if (!state.feed.isEmpty()) {
                // The mod's own feed (goal changes, health warnings, log entries) wins over the
                // lone lastLog line, which stays as the fallback for older payloads.
                ticker.setFeed(state.feed);
            } else if (!state.lastLog.isEmpty() && !state.lastLog.equals(lastLogShown)) {
                lastLogShown = state.lastLog;
                ticker.push(state.lastLog);
            }
            debug.setSummary((state.live ? "LIVE" : "PREVIEW") + "  \u00B7  " + state.bytes + " B  \u00B7  "
                    + state.phase + (state.mode.isEmpty() ? "" : "  \u00B7  " + state.mode),
                    "phase  " + state.phase + (state.phaseLabel.isEmpty() ? "" : " (" + state.phaseLabel + ")")
                            + "\nscreen " + (state.screen.isEmpty() ? "-" : state.screen)
                            + "\nstate  " + (state.live ? "from engine" : "preview fixture, no engine")
                            + ", " + state.bytes + " bytes");
        }

        /**
         * While the engine asks a character-creation question the order grid is meaningless, so it
         * gives way to the chargen buttons (and returns afterwards).
         */
        private void adaptStrip(Bridge.State state) {
            applyCreator(state.inChargen() || creatorForced);
            if (state.inChargen()) {
                return; // the creation screen asks the questions, not the engine's dialogs
            }
            if (!state.inChargen()) {
                if (!stripFor.isEmpty()) {
                    stripFor = "";
                    chargen.reset();
                    chargen.setVisibility(View.GONE);
                    dock.setVisibility(View.VISIBLE);
                }
                return;
            }
            String screen = state.screen == null || state.screen.isEmpty() ? "Chargen" : state.screen;
            if ("ChargenName".equals(screen)) {
                intent.set("Name your character", "Pick a name, reroll, or type one, then Confirm.");
            } else {
                intent.set("Character creation", "Screen: " + screen.replace("Chargen", "")
                        + (state.phaseLabel.isEmpty() ? "" : "  (" + state.phaseLabel + ")"));
            }
            if (!screen.equals(stripFor)) {
                stripFor = screen;
                dock.setVisibility(View.GONE);
                chargen.setVisibility(View.VISIBLE);
                chargen.showFor(screen);
            }
        }
    }

    /** Build the shell. `gameView` may be null -- the viewport then shows the placeholder card. */
    public static Shell create(Activity activity, View gameView) {
        return new Shell(activity, gameView, null);
    }

    /** Build the shell with somewhere to send tapped commands. */
    public static Shell create(Activity activity, View gameView, CommandSink sink) {
        return new Shell(activity, gameView, sink);
    }

    /**
     * Bar colours, the cutout mode, and the one inset mechanism this API level uses. The cutout mode
     * is a WindowManager.LayoutParams field (API 28+) rather than a theme attribute, which keeps the
     * app resource-free. DEFAULT is stated explicitly so a later change cannot silently put the
     * viewport under the punch-hole camera.
     */
    @SuppressWarnings("deprecation")
    private static void applyWindowPolicy(Activity activity, View root) {
        Window window = activity.getWindow();
        window.setStatusBarColor(Palette.EBONY);
        window.setNavigationBarColor(Palette.EBONY);

        if (Build.VERSION.SDK_INT >= 28) {
            WindowManager.LayoutParams attributes = window.getAttributes();
            attributes.layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_DEFAULT;
            window.setAttributes(attributes);
        }

        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false);
            root.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
                @Override
                public WindowInsets onApplyWindowInsets(View view, WindowInsets insets) {
                    Insets bars = insets.getInsets(
                            WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
                    view.setPadding(bars.left, bars.top, bars.right, bars.bottom);
                    return insets;
                }
            });
        }
    }
}
