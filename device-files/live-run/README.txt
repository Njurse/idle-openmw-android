Live runs on the desktop engine (OpenMW 0.51, Pelagiad), branch claude/project-thread-bw5nlp.
Screenshots are 1200x675 PNGs (downscaled from 1600x900). Older big captures in this folder
(fight*.png, tap-before.png, ...) are from earlier runs and are not part of this commit.

fight-won.png
    The kill. The feed line reads "Defeated kwama forager (18 swings, 4 landed)": the fight
    ends the moment the target is dead (combatDrive.lua), so he does not keep swinging at the corpse.
fight-after.png
    A short while later: he has left the corpse and is walking toward the next LIVE kwama in
    front of him ("walking straight at the destination" is the route recovery on the way there).
tap-door-running.png
    "Tap: enter ex_common_door_01 (the building you tapped)", walk_to directive in force, the
    door's building ahead. The destination is a standing point chosen by tapDoor.resolveApproach
    (snapped to the navmesh, reachable, in front of the door), not the old 96-unit standoff.
tap-door-entered.png
    The same walk finished: the door was used and the cell changed to "Pelagiad, Halfway Tavern"
    (label bottom right; the feed shows "Approaching enter").
tap-door-log.txt
    The log lines of the door walks: tapdoor -> which door, the approach point chosen (tag, how
    many of the 25 candidates were reachable), "Tap: ... enter", "Approaching enter".

How these were driven (dev command channel, mods/idle_openmw/dev_command.txt):
    doors            survey the doors in reach: raw findPath status, navmesh snap drift, chosen approach
    tapdoor N        tap the wall beside the Nth-nearest door (everything after the raycast)
    act NAME         run a UI action (go_out, cancel, ...)
    economy give iron longsword 1   (the skip-menu character starts with no weapon)
Start cell for the door test: "Pelagiad, Halfway Tavern" (tapdoor 4 leaves it, tapdoor 2 comes back in).

What the runs found (and what changed):
  * Door walks failed because the standing point was 96 units toward the PLAYER, often inside a
    wall or off the navmesh; now 25 candidates around the door are snapped and path-checked.
  * A tap order never ended: after a door he walked to the old cell's coordinates for up to 120 s;
    it now ends on arrival (after a short grace so the activate runs) and on any cell change.
  * An earlier give-up near the tapped spot silently voided the order (the director fell through
    to "fight"); an explicit tap now clears give-ups near its destination.
  * A walk toward a nearby enemy that kept failing starved the fight (hp fell 0.67 -> 0.07 with no
    swing); within 450 units the combat drive now takes over with straight steering.
  * Swings are now judged by health AND fatigue (bare hands only drain fatigue).
Not fixed: the skip-menu character has no skills or gear, so it hits ~4 of 18 swings and can die
to a pack of kwama; a real chargen character should do better.

--- PC session, 2026-12-26 (cutaway build F:/OpenMW-build-cutaway) ---
tavern-exit-out.png      after `act go_out` in Pelagiad, Halfway Tavern: arrived outside (exit-log lines in the report)
camera-exterior.png      Seyda Neen, `camera on`, `camera frame 0.14`, `camera cutaway 180 1500`
camera-interior-cutaway.png    Census and Excise Office with cutaway 180 1500: the screen is BLACK (bug for the camera thread)
camera-interior-nocutaway.png  the same office with `camera cutaway off`: the character, close, no roof hidden
topic-background.png / topic-rumors.png   dialogue with Teleri Helvi: "background"/"latest rumors" are not in her list, nothing happens
topic-services.png       `appcmd {"command":"topic","topic":"Services"}`: her answer shows, new topics appear (little advice, specific place)
speed-test*.txt          simulation-speed runs (docs/testing-speed.md)
