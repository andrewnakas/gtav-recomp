# Emotes

Animations on demand, an original mod in the spirit of the popular PC emote and animation menus.

Install: copy the `emotes` folder into `scripts/`.

| Key | Does |
|---|---|
| X (on foot) | the menu: actions, gestures, dances, hold, with someone, sit, favourites, walk style, mood; X again stops the emote |
| Shift + X | the last emote again |
| Left Alt + 1-6 | favourite 1-6 |

- **Actions**: the game's own ambient actions with their props: smoke, coffee, drink, lean, hang
  out, phone, photos, map, binoculars, clipboard, guard, cop, music, party, cheer, statue, push-ups,
  sit-ups, flex, yoga, jogging, sunbathing, picnic, fishing, hammer, weld, garden, leaf blower,
  clean, passed out.
- **Gestures**: wave, point, shrug, come here, no way, easy now, bring it on, hands up, crossed
  arms, kneel. **Dances**: five.
- **Hold**: a beer, a coffee, an umbrella, a phone or a rose in your hand, with a pose; you can walk
  around with it.
- **With someone**: the nearest person within 5 m comes to face you for a high five, a hug, a
  handshake or a dance together (now and then they turn you down).
- **Sit here**: on the nearest bench or chair within 3 m.
- **Favourites**: add the last emote (up to six, kept); Left Alt + 1-6 plays one.
- **Mood**: your character's face: happy, angry, sulking, stressed, smug, drunk, sleepy, injured;
  remembered. **Fall over**: a ragdoll tumble.
- **Walk style**: drunk, tipsy, injured, business, gangster, hipster, quick, sad, shady, brave,
  sassy; remembered.

Moving, jumping, aiming or shooting stops an emote (gestures that allow walking keep going). In a
car X is the game's duck, so the menu only opens on foot.

`emotes_test.lua` plays every action, gesture, dance, walk style, prop and mood and lists any the
360 data lacks, sits on a bench, does every emote with a person, plays a favourite from its key and
falls over (`tools/scripts/run_tests.sh ... emotes`).
