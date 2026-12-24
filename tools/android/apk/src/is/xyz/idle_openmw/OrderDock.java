package is.xyz.idle_openmw;

import android.content.Context;
import android.view.View;
import android.widget.GridLayout;

import java.util.ArrayList;
import java.util.List;

/** The orders, as a grid of {@link OrderTile}s. Every tile is a verb: the player directs, never steers. */
final class OrderDock extends GridLayout {

    interface Listener {
        void onOrder(String id, String label);
    }

    private final List<OrderTile> tiles = new ArrayList<>();

    OrderDock(Context context, String[][] commands, int columns, final Listener listener) {
        super(context);
        setColumnCount(columns);
        setRowCount((commands.length + columns - 1) / columns);
        for (final String[] command : commands) {
            final OrderTile tile = new OrderTile(context, command[0], command[1]);
            tile.setOnClickListener(new View.OnClickListener() {
                @Override
                public void onClick(View view) {
                    listener.onOrder(command[0], command[1]);
                }
            });
            GridLayout.LayoutParams params = new GridLayout.LayoutParams(
                    GridLayout.spec(GridLayout.UNDEFINED, 1f),
                    GridLayout.spec(GridLayout.UNDEFINED, 1f));
            params.width = 0;
            params.height = 0;
            int gap = HudKit.dp(context, 3.5f);
            params.setMargins(gap, gap, gap, gap);
            addView(tile, params);
            tiles.add(tile);
        }
    }

    /** Light the tile whose order the character is carrying out. `goal` is the director's goal id. */
    void setActiveGoal(String goal) {
        String order = orderFor(goal);
        for (OrderTile tile : tiles) {
            tile.setActive(tile.id.equals(order));
        }
    }

    /** Director goal -> the button that issues it. Unknown goals light nothing. */
    static String orderFor(String goal) {
        if (goal == null) {
            return "";
        }
        switch (goal) {
            case "fight": return "attack";
            case "flee": return "flee";
            case "explore":
            case "wander":
            case "roam": return "roam";
            case "seek_town":
            case "go_town": return "go_town";
            case "rest":
            case "survive": return "rest";
            case "wait": return "wait";
            case "talk": return "talk";
            default: return "";
        }
    }
}
