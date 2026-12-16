# Project Hitscan

Domain language for the first-person weapon and movement systems.

## Weapon state and presentation

**Fire gate**:
The set of conditions that must all hold before a shot is allowed. A blocked shot consumes no round and produces no fire effect.
_Avoid_: firing check, shooting permission

**Fire-ready**:
The state in which the active weapon and its **equip pose** are settled enough to allow the next shot.

**Equip pose**:
The procedural raise of the viewmodel when a weapon is equipped. Fire is blocked until the weapon becomes **fire-ready**.

**Empty pose**:
The viewmodel pose held while the active weapon's **Reload** is still running.

**Reload**:
The per-weapon refill of an empty clip that runs on that weapon's own timer, whether holstered or equipped.

## Movement context

**Player motor**:
The module that owns the player's velocity, **locomotion state**, **landing recovery**, slide pose, movement math and fire context. It is independent of the physics body: a physics tick steps the motor before the body moves and syncs the collision-corrected result back after the body moves.

**Locomotion state**:
The player motor's current movement context: idle, walking, mid air, or sliding. It is separate from **landing recovery**.

**Landing recovery**:
The window after a fast touchdown before the player slows back down, during which the landing pose is held and the **fire gate** blocks fire.

**Player preset**:
The single shared tuning resource for the player rig (movement, camera, viewmodel, audio and speed FX). Per-weapon tuning and user settings remain outside it.

**Input snapshot**:
The movement intent consumed by the **player motor** for one physics tick: move axes, sneak, jump press and slide press.

**Player input source**:
The module that produces one **input snapshot** per tick. The game uses the device source; tests inject a scripted source through the same seam.

**Player camera**:
The view module that observes the **player motor** and owns the camera's field of view effects, slide roll, landing kick and vertical follow of the slide pose.
