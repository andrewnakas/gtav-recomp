# Car Dealer

Buy, finance, tune, insure and sell cars: an original mod in the spirit of the popular PC
dealership and garage scripts.

Install: copy the `dealer` folder into `scripts/`. F11 opens the menu (also in the controller's
Mods menu).

- **Showroom**, at the dealership in Pillbox Hill (the car blip): 48 cars in eight classes, from
  a $4,000 scooter to a $1,000,000 supercar. Five stand on the floor while you're near, today's
  deal first. Buy one outright, on finance, or take it for a one-minute test drive.
- **Today's deal**: one car a quarter off, a different one each game day.
- **Finance**: a fifth down; the rest plus 10% in payments of a tenth of the price every ten
  minutes. Miss two in a row (not enough cash) and the car is repossessed.
- **Tuning**, at the dealership in a car: primary and secondary colour, pearl, wheel colour,
  window tint, plate style, engine, brakes, gearbox, suspension and armour (the levels the car
  has), turbo, xenon lights. Everything changes on the car at once; the bill is what you kept
  (taking parts off is free). Pay, or put it back as it was; drive off without paying and it goes
  back.
- **Sell this car**: at the dealership, in the driver's seat: 40% of its price plus half its
  upgrades, less for damage; anything still owed on it comes out of the sale.
- **Garage**: up to 12 cars per character, with colours, upgrades and plate. Deliver one to the
  nearest road (a blue blip marks your cars), store the one you're in, insure it (8% of the
  price, once).
- **Wrecks**: an insured car comes back for a $1,000 claim; an uninsured one is gone.

Money is your character's (this changes your save, as buying anything would).
Bought and delivered-from-the-dealer cars wait on the forecourt. On an early save, walking into the
showroom itself starts Franklin's story mission there; the menu works from the forecourt too.

`dealer_test.lua` buys, stores, delivers and sells a car, tunes one (bill, pay, undo, upgrades kept
through the garage), insures and wrecks it and claims it back, writes off an uninsured wreck,
finances one through a payment and a repossession, buys today's deal and takes a test drive, then
puts the money back (`tools/scripts/run_tests.sh ... dealer`).
