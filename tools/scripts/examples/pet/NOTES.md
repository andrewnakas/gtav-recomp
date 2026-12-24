# Pet Companion

A dog of your own, an original mod in the spirit of the popular PC pet companion scripts.

Install: copy the `pet` folder into `scripts/`.

| Key | Does |
|---|---|
| Right Ctrl | the menu: adopt (five breeds), name, follow, stay, guard, pet, treat, fetch, sit, bark, call, send home |
| Right Ctrl while aiming at someone | send the dog after them |

The dog follows you, jumps into your car when there is a free seat and out when you get out, and
joins your fights. Petting it heals it; if it is hurt too badly the vet has it back in two
minutes. Falling more than 120 m behind, it catches up. Its breed and name are remembered, and it
comes back when you play again or switch character.

- **Bond** (0-100, saved): petting (once every half minute), treats ($10, they heal too) and
  games of fetch raise it; being hurt badly costs 10. Wary, Friendly, Loyal, Best friend: a closer
  dog has more health (up to 500) and keeps closer at heel.
- **Play fetch**: a ball lands 12 m ahead; the dog runs for it and brings it back.
- **Guard this spot**: it stays and goes for anyone who starts a fight within 12 m.
- **Sit** and **Bark**: the game's own dog actions (ten seconds, or until you walk off).

`pet_test.lua` checks every breed is in the 360 data, then adopts, follows, stays, rides, attacks,
pets and feeds it (bond and health), sits, barks, fetches, guards, goes to the vet and back, and
goes home (`tools/scripts/run_tests.sh ... pet`).
