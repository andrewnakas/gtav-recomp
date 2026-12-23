# Robberies

Crime that pays, if you get away: an original mod in the spirit of the popular PC robbery scripts.
The game's own convenience store holdups are left as they are.

Install: copy the `robbery` folder into `scripts/`. M opens the menu (also in the controller's
Mods menu).

- **Banks** (seven branches, blips): walk in with a gun and aim at a teller. The alarm goes off
  (three stars, four once you're Wanted); keep the room covered while the bags fill (30 s).
  $25,000-60,000, yours once you lose the police; die or get arrested and it's gone. Every 20 s you
  stay after the alarm brings another star. Each bank needs 20 minutes to refill.
- **Planned heists**: menu -> Plan a bank job. Pick the bank and:
  - *Approach*: Loud (the alarm goes at once) or Quiet (nobody calls it in until a teller gets to
    the alarm, somewhere between half and nine tenths of the way, or at once if you fire a shot or
    leave the room uncovered).
  - *Crew*: none, one or two gunmen. They follow you armed and armoured, fight with you, and keep
    the room covered so you don't have to aim. Each one standing at the end takes 15%.
  - *Getaway car*: parked outside when you get close (blue). Lose the police in it for a 15% bonus.
  - *Vault*: after the drawers, crack the vault dial for twice as much again.
- **The vault dial**: Left / Right (or the D-pad) turn it, one number a press, faster held. The
  tumbler bar fills as you get close to the pin; Enter (or A) sets it. Three pins open the vault; a
  wrong pin locks the dial for 3 s. The police keep coming while you work.
- **ATMs**: stand at one, menu -> Crack this ATM: 10 s of work, $200-900; sometimes the camera
  gets you. Each ATM is empty for 10 minutes after.
- **Mugging**: aim at someone within 7 m: hands up, their wallet ($20-220), then they run.
- **Witnesses**: someone who sees an ATM job or a mugging gets out their phone (red blip, a
  countdown over them). Aim at them within 6 s and they drop it; otherwise two stars.
- **Cash trucks**: menu -> Find a cash truck: an armoured truck with two armed guards drives
  nearby. Stop it, deal with the guards, stand at the back doors and break in (8 s):
  $8,000-20,000, kept once you lose the police.
- **Your record**: jobs, money taken, best haul, and notoriety (Unknown, Known, Wanted, Public
  enemy). It rises with every job and fades by one every five minutes with no stars.

A bag of $100,000 or more slows you down on foot.

`robbery_test.lua` mugs, cracks an ATM, robs the Legion Square bank, has one witness call the police
and scares another, runs a quiet heist on Hawick with two gunmen and a getaway car (alarm, a wrong
pin, the vault, more police, the cut and the bonus) and a cash truck, with the times shortened, and
puts the money back (`tools/scripts/run_tests.sh ... robbery`).
