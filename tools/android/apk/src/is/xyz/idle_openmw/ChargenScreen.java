package is.xyz.idle_openmw;

import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Typeface;
import android.view.Gravity;
import android.view.View;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/**
 * Character creation, in the app's Morrowind look: a PLATE panel that takes the orders panel's
 * place while the character is being made (sibling of {@link InventoryPanel}).
 *
 *   NAME  ->  RACE & SEX  ->  FACE  ->  CLASS  ->  BIRTHSIGN  ->  REVIEW
 *
 * It is a pure picker: it draws the real Morrowind lists ({@link ChargenCatalog}, generated from
 * Morrowind.esm) and, on "Begin", sends ONE `chargen` command with the whole sheet. The mod
 * validates it again (scripts/idle/chargen.lua) and the fork's Player.setCharacter applies it, so
 * what the engine ends up with is not decided here. docs/chargen.md has the whole path.
 */
final class ChargenScreen extends LinearLayout {

    interface Host {
        void send(String json);

        void say(String line);
    }

    private static final String[] STEPS = { "Name", "Race", "Face", "Class", "Birthsign", "Review" };

    private static final String[] NAMES = {
            "Dralas", "Athyn", "Tedril", "Varvur", "Sadri", "Ilvi", "Mirisa", "Llevana", "Brara",
            "Vivyne", "Ragnar", "Astrid", "Marcus", "Aurelia", "Cassim", "Amira", "Ra-Jirr",
            "Waits-In-Reeds", "Gro-Mash", "Gra-Bagol", "Faelan", "Elaith", "Gaston", "Isolde" };

    private final Context context;
    private final Host host;
    private final Random random = new Random();

    private final TextView title;
    private final LinearLayout body;
    private final TextView back;
    private final TextView next;

    // the sheet being made
    private int step;
    private String name = "";
    private int race;
    private boolean female;
    private int head;
    private int hair;
    private int classIndex; // -1 = custom
    private int sign;
    // the custom class
    private String customName = "Wanderer";
    private int customSpec;
    private int customAttr1 = 4;
    private int customAttr2 = 3;
    private final boolean[] customMajor = new boolean[ChargenCatalog.SKILLS.length];
    private final boolean[] customMinor = new boolean[ChargenCatalog.SKILLS.length];

    ChargenScreen(Context context, Host host) {
        super(context);
        this.context = context;
        this.host = host;
        setOrientation(VERTICAL);
        setBackgroundDrawable(new Ornament.Frame(context, Ornament.PLATE));
        int pad = HudKit.dp(context, 10);
        setPadding(pad, pad, pad, pad);

        title = HudKit.text(context, "", Palette.GOLD_BRIGHT, 15f, Typeface.BOLD);
        addView(title, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));
        addView(new Divider(context, Palette.GILT), HudKit.margins(
                HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 0, 5, 0, 0));

        ScrollView scroll = new ScrollView(context);
        scroll.setFillViewport(true);
        body = new LinearLayout(context);
        body.setOrientation(VERTICAL);
        scroll.addView(body, new ScrollView.LayoutParams(HudKit.MATCH, HudKit.WRAP));
        scroll.setBackgroundDrawable(new Ornament.Frame(context, Ornament.WELL));
        addView(scroll, HudKit.margins(HudKit.linear(HudKit.MATCH, 0, 1f), context, 0, 6, 0, 6));

        LinearLayout foot = new LinearLayout(context);
        foot.setOrientation(HORIZONTAL);
        back = HudKit.plate(context, "Back", () -> go(step - 1));
        next = HudKit.plate(context, "Next", this::forward);
        foot.addView(back, HudKit.margins(HudKit.linear(0, HudKit.dp(context, 40), 1f), context, 0, 0, 4, 0));
        foot.addView(next, HudKit.margins(HudKit.linear(0, HudKit.dp(context, 40), 1f), context, 4, 0, 0, 0));
        addView(foot, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));

        rollAll();
        step = 0;
        render();
    }

    // ----------------------------------------------------------------- sheet

    /** A whole random character, as the "Surprise me" button and the first view of the screen. */
    void rollAll() {
        name = NAMES[random.nextInt(NAMES.length)];
        race = random.nextInt(ChargenCatalog.RACES.length);
        female = random.nextBoolean();
        head = random.nextInt(Math.max(1, headList().size()));
        hair = random.nextInt(Math.max(1, hairList().size()));
        classIndex = random.nextInt(ChargenCatalog.CLASSES.length);
        sign = random.nextInt(ChargenCatalog.SIGNS.length);
    }

    private List<String> headList() {
        return ChargenCatalog.looks(ChargenCatalog.HEADS, ChargenCatalog.RACES[race][0], female);
    }

    private List<String> hairList() {
        return ChargenCatalog.looks(ChargenCatalog.HAIRS, ChargenCatalog.RACES[race][0], female);
    }

    private static String pretty(String id) {
        // the game's own skill names, not the record ids
        switch (id) {
            case "bluntweapon": return "Blunt Weapon";
            case "handtohand": return "Hand-to-hand";
            case "heavyarmor": return "Heavy Armor";
            case "mediumarmor": return "Medium Armor";
            case "lightarmor": return "Light Armor";
            case "longblade": return "Long Blade";
            case "shortblade": return "Short Blade";
            default: break;
        }
        if (id.isEmpty()) {
            return id;
        }
        StringBuilder out = new StringBuilder();
        boolean up = true;
        for (char c : id.toCharArray()) {
            out.append(up ? Character.toUpperCase(c) : c);
            up = c == ' ' || c == '-';
        }
        return out.toString();
    }

    private static String skillLine(String csv) {
        StringBuilder out = new StringBuilder();
        for (String s : csv.split(",")) {
            if (out.length() > 0) {
                out.append(", ");
            }
            String piece = s.trim();
            int plus = piece.indexOf(" +");
            out.append(plus < 0 ? pretty(piece) : pretty(piece.substring(0, plus)) + piece.substring(plus));
        }
        return out.toString();
    }

    private static int count(boolean[] flags) {
        int n = 0;
        for (boolean f : flags) {
            if (f) {
                n++;
            }
        }
        return n;
    }

    /** The sheet exactly as scripts/idle/chargen.lua expects it. */
    JSONObject sheet() throws JSONException {
        JSONObject sheet = new JSONObject();
        sheet.put("name", name.trim());
        sheet.put("race", ChargenCatalog.RACES[race][0]);
        sheet.put("female", female);
        List<String> heads = headList();
        List<String> hairs = hairList();
        if (!heads.isEmpty()) {
            sheet.put("head", heads.get(head % heads.size()));
        }
        if (!hairs.isEmpty()) {
            sheet.put("hair", hairs.get(hair % hairs.size()));
        }
        if (classIndex >= 0) {
            sheet.put("class", ChargenCatalog.CLASSES[classIndex][0]);
        } else {
            JSONObject custom = new JSONObject();
            custom.put("custom", true);
            custom.put("name", customName.trim());
            custom.put("specialization", new String[] { "combat", "magic", "stealth" }[customSpec]);
            custom.put("attributes", new JSONArray().put(ChargenCatalog.ATTRIBUTES[customAttr1])
                    .put(ChargenCatalog.ATTRIBUTES[customAttr2]));
            JSONArray major = new JSONArray();
            JSONArray minor = new JSONArray();
            for (int i = 0; i < ChargenCatalog.SKILLS.length; i++) {
                if (customMajor[i]) {
                    major.put(ChargenCatalog.SKILLS[i]);
                }
                if (customMinor[i]) {
                    minor.put(ChargenCatalog.SKILLS[i]);
                }
            }
            custom.put("major", major);
            custom.put("minor", minor);
            sheet.put("class", custom);
        }
        sheet.put("birthSign", ChargenCatalog.SIGNS[sign][0]);
        return sheet;
    }

    /** Why the sheet cannot be sent yet, or null. */
    private String problem() {
        if (name.trim().isEmpty()) {
            return "Your character needs a name.";
        }
        if (classIndex < 0) {
            if (customName.trim().isEmpty()) {
                return "Name your class.";
            }
            if (customAttr1 == customAttr2) {
                return "Pick two different attributes.";
            }
            if (count(customMajor) != 5 || count(customMinor) != 5) {
                return "A class needs 5 major and 5 minor skills.";
            }
            for (int i = 0; i < customMajor.length; i++) {
                if (customMajor[i] && customMinor[i]) {
                    return pretty(ChargenCatalog.SKILLS[i]) + " cannot be both major and minor.";
                }
            }
        }
        return null;
    }

    // ----------------------------------------------------------------- flow

    private void forward() {
        if (step == 0 && name.trim().isEmpty()) {
            host.say("Your character needs a name.");
            return;
        }
        if (step == 3 && classIndex < 0 && problem() != null) {
            host.say(problem());
            return;
        }
        if (step < STEPS.length - 1) {
            go(step + 1);
            return;
        }
        String why = problem();
        if (why != null) {
            host.say(why);
            return;
        }
        try {
            JSONObject payload = new JSONObject();
            payload.put("sheet", sheet());
            payload.put("finish", true);
            JSONObject command = new JSONObject();
            command.put("command", "chargen");
            command.put("payload", payload);
            android.util.Log.i("idle-chargen", "SEND " + command.toString());
            host.send(command.toString());
            host.say("Beginning as " + name.trim() + "...");
        } catch (JSONException e) {
            host.say("Could not build the character: " + e.getMessage());
        }
    }

    private void go(int to) {
        step = Math.max(0, Math.min(STEPS.length - 1, to));
        render();
    }

    private void render() {
        title.setText("CHARACTER  \u00B7  " + (step + 1) + "/" + STEPS.length + "  " + STEPS[step].toUpperCase());
        back.setAlpha(step == 0 ? 0.35f : 1f);
        next.setText(step == STEPS.length - 1 ? "Begin" : "Next");
        body.removeAllViews();
        switch (step) {
            case 0:
                drawName();
                break;
            case 1:
                drawRace();
                break;
            case 2:
                drawFace();
                break;
            case 3:
                drawClass();
                break;
            case 4:
                drawSign();
                break;
            default:
                drawReview();
                break;
        }
    }

    // ----------------------------------------------------------------- pieces

    private TextView chip(String label, boolean selected, Runnable action) {
        TextView chip = HudKit.plate(context, label, action);
        chip.setTextColor(selected ? Palette.GOLD_BRIGHT : Palette.TAN);
        chip.setBackgroundDrawable(new Ornament.Frame(context, selected ? Ornament.PLATE : Ornament.TILE));
        chip.setPadding(HudKit.dp(context, 6), HudKit.dp(context, 7), HudKit.dp(context, 6), HudKit.dp(context, 7));
        return chip;
    }

    /** Chips in rows of `perRow`. */
    private void grid(String[] labels, int selected, int perRow, java.util.function.IntConsumer onPick) {
        LinearLayout row = null;
        for (int i = 0; i < labels.length; i++) {
            if (i % perRow == 0) {
                row = new LinearLayout(context);
                row.setOrientation(HORIZONTAL);
                body.addView(row, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));
            }
            final int index = i;
            row.addView(chip(labels[i], i == selected, () -> onPick.accept(index)), HudKit.margins(
                    HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 2, 2, 2));
        }
        // keep the last row's chips the same width as the others
        if (row != null) {
            for (int i = labels.length % perRow; i > 0 && i < perRow; i++) {
                row.addView(new View(context), HudKit.linear(0, 1, 1f));
            }
        }
    }

    /** A parchment box of dark-ink text, the in-game dialogue scroll. */
    private void scroll(String heading, String text) {
        LinearLayout box = new LinearLayout(context);
        box.setOrientation(VERTICAL);
        box.setBackgroundDrawable(new Ornament.Frame(context, Ornament.SCROLL));
        int pad = HudKit.dp(context, 9);
        box.setPadding(pad, pad, pad, pad);
        box.addView(HudKit.text(context, heading, Palette.INK, 14f, Typeface.BOLD));
        TextView t = HudKit.text(context, text, Palette.INK, 11.5f, Typeface.NORMAL);
        t.setLineSpacing(0f, 1.15f);
        box.addView(t, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 0, 4, 0, 0));
        body.addView(box, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 2, 6, 2, 0));
    }

    private void promptText(String heading, String current, java.util.function.Consumer<String> done) {
        final EditText input = new EditText(context);
        input.setSingleLine(true);
        input.setText(current);
        input.setSelection(current.length());
        new AlertDialog.Builder(context)
                .setTitle(heading)
                .setView(input)
                .setPositiveButton("Use", (d, w) -> {
                    String value = input.getText().toString().trim();
                    if (!value.isEmpty()) {
                        done.accept(value.length() > 31 ? value.substring(0, 31) : value);
                    }
                })
                .setNegativeButton("Cancel", null)
                .show();
    }

    // ----------------------------------------------------------------- steps

    private void drawName() {
        TextView big = HudKit.text(context, name.isEmpty() ? "(no name yet)" : name, Palette.PARCHMENT, 26f,
                Typeface.BOLD);
        big.setGravity(Gravity.CENTER);
        body.addView(big, HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 0, 14, 0, 12));
        String[] picks = new String[3];
        for (int i = 0; i < picks.length; i++) {
            picks[i] = NAMES[random.nextInt(NAMES.length)];
        }
        grid(picks, -1, 3, i -> {
            name = picks[i];
            render();
        });
        LinearLayout tools = new LinearLayout(context);
        tools.setOrientation(HORIZONTAL);
        tools.addView(chip("Type a name", false, () -> promptText("Character name", name, v -> {
            name = v;
            render();
        })), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 8, 2, 2));
        tools.addView(chip("Surprise me", false, () -> {
            rollAll();
            go(5);
        }), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 8, 2, 2));
        body.addView(tools, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));
    }

    private void drawRace() {
        String[] labels = new String[ChargenCatalog.RACES.length];
        for (int i = 0; i < labels.length; i++) {
            labels[i] = ChargenCatalog.RACES[i][1];
        }
        grid(labels, race, 2, i -> {
            race = i;
            head = 0;
            hair = 0;
            render();
        });
        LinearLayout sex = new LinearLayout(context);
        sex.setOrientation(HORIZONTAL);
        sex.addView(chip("Male", !female, () -> {
            female = false;
            head = 0;
            hair = 0;
            render();
        }), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 6, 2, 2));
        sex.addView(chip("Female", female, () -> {
            female = true;
            head = 0;
            hair = 0;
            render();
        }), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 6, 2, 2));
        body.addView(sex, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));

        String[] r = ChargenCatalog.RACES[race];
        scroll(r[1], "Skills: " + skillLine(r[2])
                + "\n\nAttributes (male/female): " + r[3].replace(", ", "  ") + "\n\nPowers: " + skillLine(r[4]));
    }

    private void drawFace() {
        List<String> heads = headList();
        List<String> hairs = hairList();
        stepper("Face", heads.size(), head, d -> {
            head = wrap(head + d, heads.size());
            render();
        });
        stepper("Hair", hairs.size(), hair, d -> {
            hair = wrap(hair + d, hairs.size());
            render();
        });
        scroll(ChargenCatalog.RACES[race][1] + ", " + (female ? "female" : "male"),
                "Face " + (heads.isEmpty() ? "-" : heads.get(head % heads.size()))
                        + "\nHair " + (hairs.isEmpty() ? "-" : hairs.get(hair % hairs.size()))
                        + "\n\nThese are the game's own head and hair records; the look is applied when you begin.");
    }

    private static int wrap(int value, int size) {
        return size <= 0 ? 0 : ((value % size) + size) % size;
    }

    private void stepper(String label, int total, int index, java.util.function.IntConsumer move) {
        LinearLayout row = new LinearLayout(context);
        row.setOrientation(HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.addView(chip("<", false, () -> move.accept(-1)), HudKit.margins(
                HudKit.linear(HudKit.dp(context, 52), HudKit.WRAP, 0f), context, 2, 8, 2, 2));
        TextView mid = HudKit.text(context, label + "  " + (total == 0 ? 0 : index + 1) + " / " + total,
                Palette.PARCHMENT, 15f, Typeface.BOLD);
        mid.setGravity(Gravity.CENTER);
        row.addView(mid, HudKit.linear(0, HudKit.WRAP, 1f));
        row.addView(chip(">", false, () -> move.accept(1)), HudKit.margins(
                HudKit.linear(HudKit.dp(context, 52), HudKit.WRAP, 0f), context, 2, 8, 2, 2));
        body.addView(row, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));
    }

    private void drawClass() {
        if (classIndex < 0) {
            // the editor needs the room: the premade list steps aside while a custom class is made
            body.addView(chip("\u2039 Choose a premade class instead", false, () -> {
                classIndex = 0;
                render();
            }), HudKit.margins(HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f), context, 2, 2, 2, 6));
            drawCustomClass();
            return;
        }
        String[] labels = new String[ChargenCatalog.CLASSES.length + 1];
        for (int i = 0; i < ChargenCatalog.CLASSES.length; i++) {
            labels[i] = ChargenCatalog.CLASSES[i][1];
        }
        labels[labels.length - 1] = "Custom...";
        grid(labels, classIndex < 0 ? labels.length - 1 : classIndex, 3, i -> {
            classIndex = i == labels.length - 1 ? -1 : i;
            render();
        });
        if (classIndex >= 0) {
            String[] c = ChargenCatalog.CLASSES[classIndex];
            scroll(c[1], pretty(c[2]) + " specialization\nFavored: " + pretty(c[3]) + ", " + pretty(c[4])
                    + "\n\nMajor: " + skillLine(c[5]) + "\nMinor: " + skillLine(c[6]));
        } else {
            drawCustomClass();
        }
    }

    private void drawCustomClass() {
        String[] specs = { "Combat", "Magic", "Stealth" };
        LinearLayout a = new LinearLayout(context);
        a.setOrientation(HORIZONTAL);
        a.addView(chip("Name: " + customName, false, () -> promptText("Class name", customName, v -> {
            customName = v;
            render();
        })), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 8, 2, 2));
        a.addView(chip(specs[customSpec], false, () -> {
            customSpec = (customSpec + 1) % 3;
            render();
        }), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 8, 2, 2));
        body.addView(a, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));

        LinearLayout b = new LinearLayout(context);
        b.setOrientation(HORIZONTAL);
        b.addView(chip(pretty(ChargenCatalog.ATTRIBUTES[customAttr1]), false, () -> {
            customAttr1 = (customAttr1 + 1) % ChargenCatalog.ATTRIBUTES.length;
            render();
        }), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 2, 2, 2));
        b.addView(chip(pretty(ChargenCatalog.ATTRIBUTES[customAttr2]), false, () -> {
            customAttr2 = (customAttr2 + 1) % ChargenCatalog.ATTRIBUTES.length;
            render();
        }), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 2, 2, 2));
        body.addView(b, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));

        LinearLayout c = new LinearLayout(context);
        c.setOrientation(HORIZONTAL);
        c.addView(chip("Major " + count(customMajor) + "/5", false, () -> pickSkills("Major skills", customMajor, customMinor)),
                HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 2, 2, 2));
        c.addView(chip("Minor " + count(customMinor) + "/5", false, () -> pickSkills("Minor skills", customMinor, customMajor)),
                HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 2, 2, 2));
        body.addView(c, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));

        String why = problem();
        scroll(customName, specs[customSpec] + " specialization\nFavored: "
                + pretty(ChargenCatalog.ATTRIBUTES[customAttr1]) + ", " + pretty(ChargenCatalog.ATTRIBUTES[customAttr2])
                + "\n\n" + (why == null ? "Ready." : why));
    }

    private void pickSkills(String heading, final boolean[] mine, final boolean[] other) {
        final String[] labels = new String[ChargenCatalog.SKILLS.length];
        final boolean[] checked = mine.clone();
        for (int i = 0; i < labels.length; i++) {
            labels[i] = pretty(ChargenCatalog.SKILLS[i]) + (other[i] ? "  (taken)" : "");
        }
        new AlertDialog.Builder(context)
                .setTitle(heading + " - choose 5")
                .setMultiChoiceItems(labels, checked, (d, which, on) -> {
                    if (other[which]) {
                        checked[which] = false;
                        ((AlertDialog) d).getListView().setItemChecked(which, false);
                    }
                })
                .setPositiveButton("Done", (d, w) -> {
                    System.arraycopy(checked, 0, mine, 0, mine.length);
                    render();
                })
                .setNegativeButton("Cancel", null)
                .show();
    }

    private void drawSign() {
        String[] labels = new String[ChargenCatalog.SIGNS.length];
        for (int i = 0; i < labels.length; i++) {
            labels[i] = ChargenCatalog.SIGNS[i][1];
        }
        grid(labels, sign, 3, i -> {
            sign = i;
            render();
        });
        String[] s = ChargenCatalog.SIGNS[sign];
        scroll(s[1], "Born under " + s[0] + ".\n\nBlessings: " + skillLine(s[2]));
    }

    private void drawReview() {
        String className = classIndex >= 0 ? ChargenCatalog.CLASSES[classIndex][1] : customName + " (custom)";
        scroll(name, ChargenCatalog.RACES[race][1] + ", " + (female ? "female" : "male")
                + "\n" + className
                + "\n" + ChargenCatalog.SIGNS[sign][1]
                + "\n\nThe character will play itself; you guide it. Tap Begin to be born into the world.");
        LinearLayout tools = new LinearLayout(context);
        tools.setOrientation(HORIZONTAL);
        tools.addView(chip("Roll again", false, () -> {
            rollAll();
            render();
        }), HudKit.margins(HudKit.linear(0, HudKit.WRAP, 1f), context, 2, 8, 2, 2));
        body.addView(tools, HudKit.linear(HudKit.MATCH, HudKit.WRAP, 0f));
    }

    /** For tests: jump to a step. */
    void showStep(int to) {
        go(to);
    }

    static List<String> stepNames() {
        List<String> out = new ArrayList<String>();
        for (String s : STEPS) {
            out.add(s);
        }
        return out;
    }
}
