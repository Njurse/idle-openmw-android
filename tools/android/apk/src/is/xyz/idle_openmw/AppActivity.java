package is.xyz.idle_openmw;

import android.app.Activity;
import android.os.Bundle;

/**
 * The UI without the engine: the shell on its own, for a device that cannot run libopenmw.so.
 *
 * WHY THIS ACTIVITY EXISTS AT ALL
 * -------------------------------
 * The APK is arm64-v8a because that is what the published OpenMW Android dependency archive is, and
 * a host-emulated arm64 device is not available: QEMU2 refuses `Avd's CPU Architecture 'arm64' is
 * not supported ... on x86_64 host` (docs/android.md). So the local AVD -- Android 14, x86_64, 4 KB
 * pages, `idle_openmw` -- can never load the engine.
 *
 * It CAN run this. Same Java, same view tree, same papyrus and gold: everything except the engine.
 * That is what makes the UI itself reviewable from this machine instead of only on a phone, which is
 * the whole point of "test from within there" (docs/status.md).
 *
 * It cannot be folded into {@code MainActivity}: SDLActivity.onCreate has no path that skips the
 * native library load (SDLActivity.java:334-379 -- a failed load raises an AlertDialog and returns
 * before setContentView), and a Java subclass cannot call past its superclass to Activity.onCreate.
 * Two activities is the honest way to have two starts.
 */
public class AppActivity extends Activity {

    private AppUi.Shell shell;
    private final PreviewEngine preview = new PreviewEngine();

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        shell = AppUi.create(this, null, new AppUi.CommandSink() {
            @Override
            public void send(String json) {
                // No engine in this build: the order is real (it is what WOULD go over the bridge), it
                // just has nowhere to go. Logging it keeps the tap path honest rather than silent.
                android.util.Log.i("IdleOpenMW", "command (no engine attached): " + json);
                // The outfit orders DO something here: the preview engine applies them and reports
                // back, so the inventory screen can be used (and photographed) without an engine.
                String next = preview.handle(json);
                if (next != null) {
                    Bridge.deliver(next, false);
                }
            }
        });
        shell.setPlaceholder("Game view\n\n(this build carries no engine)");
        shell.setCaption("no engine in this build");
        shell.setGoal("UI preview",
                "This is the UI-only build: no libopenmw.so is packaged, so the viewport shows a "
                        + "placeholder instead of the game.");
        shell.setGold("Gold --   lvl --");

        setContentView(shell.root);

        // Drive the shell with the SAME path the engine uses, so what an emulator screenshot shows
        // is the real renderer holding fake numbers. The footer names the difference
        // (Bridge.State.live), because a fixture that looks like live data is a trap.
        Bridge.listen(new Bridge.Listener() {
            @Override
            public void onEngineState(Bridge.State state) {
                shell.applyState(state);
            }
        });
        // Debug entry for the emulator: `am start -n .../.AppActivity --ez talk true [--ez wired true]`
        // opens the canned conversation, so the TALK view can be photographed without an engine.
        // The `talk` order does the same from the UI. Preview builds only: this is the no-engine
        // activity, and the real engine reports its own conversation.
        android.content.Intent launch = getIntent();
        if (launch != null && launch.getBooleanExtra("talk", false)) {
            preview.startTalk(launch.getBooleanExtra("wired", false));
        }
        // `--ef health 0.18` shows the wounded and critical looks (portrait, throbbing bar).
        if (launch != null) {
            preview.health = launch.getFloatExtra("health", -1f);
        }
        Bridge.deliver(preview.report(), false);
        // `--ez chargen true` opens character creation without an engine, for screenshots.
        if (launch != null && launch.getBooleanExtra("chargen", false)) {
            shell.showCreator(true, true);
        }
    }

    @Override
    public void onBackPressed() {
        if (shell != null && shell.handleBack()) {
            return;
        }
        super.onBackPressed();
    }

    /** The shell, so a driver (adb, an instrumentation test) can push values into it. */
    public AppUi.Shell shell() {
        return shell;
    }
}
