# Side Jobs

An original mod in the spirit of the popular PC job scripts (ride-hailing driver, ambulance,
tow truck, firefighter, delivery, pilot and train driver missions).

Install: copy the `jobs` folder into `scripts/`.

| Key | Does |
|---|---|
| ` (left of 1) | menu: start any of the seven jobs, get its vehicle, stop the job, your career |

- **Taxi**, in any car with a free seat: a nearby pedestrian (blue blip) waits for you; stop next
  to them and they get in, then follow the yellow route to where they asked (0.5 to 3.5 km away)
  and stop there. Fare: $10 plus $35 a km, and a 25% tip if the ride was quick. The next fare
  comes by itself.
- **Paramedic**, in an ambulance: someone is hurt 250-550 m away (red blip, timer). Stop next to
  them and they are loaded in; then the nearest hospital, before the timer runs out. Pay: $150 plus
  $60 a km, plus a bonus for the seconds left.
- **Towing**, in a tow truck (the menu has one): a broken-down car 250-600 m away (yellow).
  Back up to it and it is hooked; bring it to the impound lot in Davis. $180, $70 more within
  four minutes.
- **Firefighter**, in a fire truck: a car is burning 250-600 m away; it catches when you get
  close. Put it and the fires around it out within three minutes: $220 plus a dollar a second
  left.
- **Deliveries**, in a van or a box truck: three parcels to three addresses; stop at each for two
  seconds. $60 a parcel, $120 more for the round within six minutes.
- **Flight school**, in a plane or helicopter (the menu has a helicopter): six rings in the air
  around where you took off, then land back there. $300, more for a quick flight.
- **Train driver**: a freight train on the nearest track, you in the cab. Accelerate and brake
  set the speed; stop within 40 m of the station (the HUD counts the metres down): $120 plus a
  bonus for a precise stop. Overshoot by 80 m and you missed it.
- **Career**: each job has a rank, saved: Trainee, Regular (5 done), Seasoned (15), Expert (30),
  Legend (50), paying 1.0, 1.1, 1.25, 1.4 and 1.6 times. The Career page lists every job's rank,
  jobs done, money earned and what's left to the next rank.
- **Streaks**: each paid job in a shift adds 5% (up to 50%) to the next; a miss (a passenger who
  gives up, a patient lost, a fire that spreads, a missed round) ends it. The HUD shows the rank,
  the pay rate and the streak; stopping shows the shift's jobs, money and best streak.
- Money goes to the character you play (this changes your save, as buying something would).

How it works: passengers are ambient peds made mission entities that ignore events while they
ride; destinations are landmarks snapped to the nearest road (`GET_NTH_CLOSEST_VEHICLE_NODE`), and
patients stand on a safe sidewalk spot (`GET_SAFE_COORD_FOR_PED`), kept ragdolled until loaded.

`jobs_test.lua` drives one of each job to the pay, moving the car between stops, then checks a
promotion, the streak pay and the shift summary (`tools/scripts/run_tests.sh ... jobs`); the money
it earns is put back.
