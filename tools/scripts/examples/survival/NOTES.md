# Survival Needs

Hunger, thirst and sleep, an original mod in the spirit of the popular PC survival scripts.

Install: copy the `survival` folder into `scripts/`. F9 opens the menu (also in the controller's
Mods menu).

- Three bars, bottom right: food, water, energy. From full they last about 45, 30 and 60 real
  minutes at rest, faster when you run, sprint, swim or fight.
- **Buy** in any of 19 convenience stores (24/7, LTD, Rob's: stand inside), at a vending machine
  or a hot dog / burger stand: snack bar, sandwich, hot dog, burger, water, soda, coffee, energy
  drink, medicine; have it now or carry it.
- **Drink the water** standing in a river, lake or the sea: free, but four times in ten you get
  sick: food and water run down half again as fast and the world sways for ten minutes, unless
  you take medicine.
- A meal that fills you up heals a little; an energy drink lets you sprint faster for a minute.
- **Eat or drink** what you carry, anywhere.
- **Sleep** on foot with no wanted level: 8 hours pass, energy and health are full, you wake a
  little hungrier. Or **nap**: 2 hours, a third of your energy.
- **Difficulty**: easy (twice as long), normal, hard, survivalist (about a third as long); saved.
- Below a quarter you are warned and the bar blinks red. Empty food or water costs health; empty
  energy blurs your view and means no sprinting and a slower walk.
- Michael, Franklin and Trevor each have their own needs and pockets, saved. Money comes from
  the character you play (this changes your save). Dying leaves you at 70% or more of each.

`config` at the top of `main.lua` sets the times and the key.

`survival_test.lua` speeds up the bars, buys at the Strawberry 24/7 and at a burger stand, eats
to heal, takes an energy drink, drinks sea water and gets sick and cured, compares difficulties,
runs out of food and energy, sleeps and naps (`tools/scripts/run_tests.sh ... survival`).
