# ADR 0001: One player rig preset owned by PlayerMovement

## Status

Accepted

## Context

The player rig's tuning used to live as exported properties on each module:
`PlayerMovement`, `WeaponHolder`, `PlayerSounds`, `SpeedLineParticles` and the
camera code inside `PlayerMovement`. Every scene variant either inherited all of
those defaults or overrode a scattered set of properties on the player node.
That duplicated tuning across modules, made the level override block hard to
read, and gave the same visual setting several owners.

The alternative was to keep per-component exports and move only the level
overrides into a scene-level configuration, or to introduce a global singleton
for all player tuning.

## Decision

Use one flat `PlayerPreset` resource as the player rig's tuning data.

- `PlayerMovement` holds the single `PlayerPreset` reference for the scene.
- Every other player view (`WeaponHolder`, `PlayerCamera`, `PlayerSounds`,
  `SpeedLineParticles`) caches that reference on ready and reads its own slice
  directly. No view copies values into its own exported fields.
- `Scenes/player.tscn` assigns `Presets/player_default.tres`; a level that needs
  different feel assigns its own preset resource (`Presets/player_level_1.tres`)
  instead of overriding properties on the player instance.
- Per-weapon tuning stays on each `Weapon`. User settings such as field of view,
  mouse sensitivity and pointer lock stay in `GlobalSettings`.

## Consequences

**Positive**

- One place to inspect or author the feel of the whole player rig.
- Views read the same values as the motor without copying or synchronization.
- A level variant is one resource assignment rather than a block of node
  overrides.
- The preset is plain data, so tests can construct a custom `PlayerPreset`
  without touching scene files or global state.

**Negative / trade-offs**

- The tuning resource is shared by several modules, so changing a field affects
  every view that reads it; ownership is clear, but the file has many groups.
- Views depend on the player rig's preset being present and cached before they
  read it, so scene wiring and ready order matter.
- Adding a new tuning value requires touching `PlayerPreset` and its owning view
  rather than adding an export only where it is used.
- `PlayerPreset` is flat with export groups rather than a tree of sub-resources;
  this keeps field access simple at the cost of a larger single resource.
