package is.xyz.idle_openmw;

import android.app.Activity;
import android.content.DialogInterface;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.util.Random;

/**
 * The orders panel's stand-in during character creation.
 *
 * While the engine is asking chargen questions the order grid means nothing (the director holds), so
 * this swaps in buttons that answer them. Lua cannot name the character or press a native dialog's
 * OK (docs/chargen.md), so these type into the engine's focused widget through {@link AppUi#keys}.
 */
final class ChargenStrip extends LinearLayout {

    interface Said {
        void said(String message);
    }

    private static final String[] NAMES = {
            "Nerevan", "Dralas", "Ilvi", "Sadri", "Athyn", "Mirisa", "Tedril", "Varvur",
            "Fenas", "Llevana", "Serjo", "Galsa", "Ondres", "Brara", "Rilvase", "Taren",
            "Aldyn", "Medyn", "Neloth", "Vivyne", "Hlaren", "Dreynis", "Uvren", "Selyn",
    };

    private final Activity activity;
    private final Said said;
    private final Random random = new Random();
    private String builtFor = "";
    private String pickedName = "";

    ChargenStrip(Activity activity, Said said) {
        super(activity);
        this.activity = activity;
        this.said = said;
        setOrientation(VERTICAL);
    }

    /** Build the strip for a screen once; the same screen again is a no-op. */
    void showFor(String screen) {
        if (screen.equals(builtFor)) {
            return;
        }
        builtFor = screen;
        build(screen);
    }

    void reset() {
        builtFor = "";
    }

    private void build(String screen) {
        removeAllViews();
        if ("ChargenName".equals(screen)) {
            LinearLayout names = row();
            for (int i = 0; i < 3; i++) {
                final String name = NAMES[random.nextInt(NAMES.length)];
                names.addView(button(name, new Runnable() {
                    @Override
                    public void run() {
                        pick(name);
                    }
                }), cell());
            }
            addView(names, rowParams());
            LinearLayout tools = row();
            tools.addView(button("Reroll", new Runnable() {
                @Override
                public void run() {
                    build("ChargenName");
                }
            }), cell());
            tools.addView(button("Random", new Runnable() {
                @Override
                public void run() {
                    pick(NAMES[random.nextInt(NAMES.length)]);
                }
            }), cell());
            tools.addView(button("Type\u2026", new Runnable() {
                @Override
                public void run() {
                    prompt();
                }
            }), cell());
            addView(tools, rowParams());
            LinearLayout confirm = row();
            confirm.addView(button("Confirm", new Runnable() {
                @Override
                public void run() {
                    if (pickedName.isEmpty()) {
                        pick(NAMES[random.nextInt(NAMES.length)]);
                    }
                    enter("confirm name " + pickedName);
                }
            }), cell());
            addView(confirm, rowParams());
        } else {
            LinearLayout one = row();
            one.addView(button("Accept / Next", new Runnable() {
                @Override
                public void run() {
                    enter("accept " + builtFor);
                }
            }), cell());
            addView(one, rowParams());
        }
    }

    private void pick(String name) {
        pickedName = name;
        AppUi.EngineKeys keys = AppUi.keys;
        if (keys != null) {
            try {
                keys.replaceText(name);
            } catch (Throwable t) {
                said.said("name entry failed: " + t);
            }
        }
        said.said("name: " + name + "  (tap Confirm)");
    }

    private void enter(String what) {
        AppUi.EngineKeys keys = AppUi.keys;
        if (keys != null) {
            try {
                keys.enter();
            } catch (Throwable t) {
                said.said("enter failed: " + t);
            }
        }
        said.said(what);
    }

    private void prompt() {
        final EditText input = new EditText(activity);
        input.setSingleLine(true);
        input.setText(pickedName);
        new android.app.AlertDialog.Builder(activity)
                .setTitle("Character name")
                .setView(input)
                .setPositiveButton("Use", new DialogInterface.OnClickListener() {
                    @Override
                    public void onClick(DialogInterface d, int w) {
                        String name = input.getText().toString().trim();
                        if (!name.isEmpty()) {
                            pick(name);
                        }
                    }
                })
                .setNegativeButton("Cancel", null)
                .show();
    }

    private LinearLayout row() {
        LinearLayout row = new LinearLayout(activity);
        row.setOrientation(HORIZONTAL);
        return row;
    }

    private LayoutParams rowParams() {
        return new LayoutParams(HudKit.MATCH, 0, 1f);
    }

    private LayoutParams cell() {
        return HudKit.margins(new LayoutParams(0, HudKit.MATCH, 1f), activity, 3.5f, 3.5f, 3.5f,
                3.5f);
    }

    private TextView button(String label, Runnable action) {
        return HudKit.plate(activity, label, action);
    }
}
