# Side Jobs

An original mod in the spirit of the popular PC job scripts (ride-hailing driver, ambulance
missions).

Install: copy the `jobs` folder into `scripts/`.

| Key | Does |
|---|---|
| ` (left of 1) | menu: start taxi fares, start paramedic calls, get an ambulance, stop the job |

- **Taxi**, in any car with a free seat: a nearby pedestrian (blue blip) waits for you; stop next
  to them and they get in, then follow the yellow route to where they asked (0.5 to 3.5 km away)
  and stop there. Fare: $10 plus $35 a km, and a 25% tip if the ride was quick. The next fare
  comes by itself.
- **Paramedic**, in an ambulance: someone is hurt 250-550 m away (red blip, timer). Stop next to
  them and they are loaded in; then the nearest hospital, before the timer runs out. Pay: $150 plus
  $60 a km, plus a bonus for the seconds left.
- Money goes to the character you play (this changes your save, as buying something would).

How it works: passengers are ambient peds made mission entities that ignore events while they
ride; destinations are landmarks snapped to the nearest road (`GET_NTH_CLOSEST_VEHICLE_NODE`), and
patients stand on a safe sidewalk spot (`GET_SAFE_COORD_FOR_PED`), kept ragdolled until loaded.

`jobs_test.lua` drives one fare and one call to the pay, moving the car between stops
(`tools/scripts/run_tests.sh ... jobs`); the money it earns is put back.
