# Street Races

Checkpoint races against AI rivals, an original mod in the spirit of the popular PC street
racing scripts.

Install: copy the `races` folder into `scripts/`.

| Key | Does |
|---|---|
| N (in a car) | the menu: mode, track, fee, side bet, start, challenge, quit, options, your record, record a track |
| Left Shift | in a race: boost (the bar at the bottom right; it refills) |
| Shift + N | while recording: drop a checkpoint where you are |

- **Modes**: *Race* against 1-7 rivals; *Time trial* alone, against gold, silver and bronze times
  and the see-through ghost of your best run on that track; *Knockout*, where the last racer is
  out each time the leader passes another stretch of checkpoints, and the last one standing wins.
- **Tracks**: Downtown Sprint, Beach Run, Mission Row Circuit (laps), East Side Dash, three of
  your own (record them by driving), and a *random sprint* of 1, 2 or 3.5 km along the roads from
  wherever you are.
- **Challenge the car ahead**: pull up behind someone and pick it from the menu: a one-on-one
  random sprint from here, rolling start, for the entry fee.
- **The race**: the grid behind the start, 3-2-1-go. The yellow route leads to the next
  checkpoint. The HUD shows position, checkpoint, lap, time, the next medal (time trial), a
  leaderboard (left), and at each checkpoint the split against your best run (green ahead, red
  behind). A results board shows every racer's place and time at the end.
- **Options**: rivals, rival skill (Easy, Normal, Hard), catch-up (rivals well ahead ease off,
  rivals well behind push), traffic (normal, light, none), cops (two stars at the start, double
  prize), boost, laps for circuits and your own tracks, the random sprint length.
- **Money**: entry fee $0-10,000: first takes three times it, second one and a half (three racers
  or more); cops double that. A side bet on yourself pays double if you win.
- **Your record**: races, wins, podiums, money won and reputation (Rookie, Regular, Pro, Legend).
  Best times, medals, splits and ghosts are kept per track; the menu shows the best time and medal.
- Out of the car for 10 s, or a wrecked car, is a DNF. The setup is kept between sessions.

Rival cars and drivers come from the game's own (sports cars, muscle cars); their AI drives to
each checkpoint in turn. A rival that stays stuck for about 9 s is put back on the road 20 m
on, so a race never waits on a wedged car. Checkpoints snap to the nearest road as you approach them.

`races_test.lua` checks every track point is near a road, records a track, races it (grid,
countdown, rivals driving, prize, best time, ghost, results board), runs a time trial against that
ghost (medals, boost, splits), a knockout with cops and a side bet, two laps, a random sprint, a
challenge and a DNF (`tools/scripts/run_tests.sh ... races`).
