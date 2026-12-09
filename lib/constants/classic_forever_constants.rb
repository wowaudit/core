# Talent tree ids of the profile-forever specializations endpoint, in in-game tree order.
# They overlap with retail playable specialization ids, so they are never stored as a spec themselves.
FOREVER_TALENT_TREES = {
  1 => [26, 256, 257],    # Warrior: Arms, Fury, Protection
  2 => [594, 267, 184],   # Paladin: Holy, Protection, Retribution
  3 => [50, 163, 51],     # Hunter: Beast Mastery, Marksmanship, Survival
  4 => [253, 38, 39],     # Rogue: Assassination, Combat, Subtlety
  5 => [613, 56, 78],     # Priest: Discipline, Holy, Shadow
  7 => [375, 373, 374],   # Shaman: Elemental, Enhancement, Restoration
  8 => [237, 8, 6],       # Mage: Arcane, Fire, Frost
  9 => [355, 354, 593],   # Warlock: Affliction, Demonology, Destruction
  11 => [574, 134, 573],  # Druid: Balance, Feral Combat, Restoration
}.freeze

# The retail spec ids that our Forever character values use, per tree
FOREVER_SPEC_IDS = {
  1 => [71, 72, 73],
  2 => [65, 66, 70],
  3 => [253, 254, 255],
  4 => [259, 260, 261],
  5 => [256, 257, 258],
  7 => [262, 263, 264],
  8 => [62, 63, 64],
  9 => [265, 266, 267],
  11 => [102, 103, 105],
}.freeze

FOREVER_FERAL_BEAR_SPEC_ID = 104
# Talent definition ids. A bear build takes Thick Hide without Shredding Attacks, anything else in Feral is a cat.
FOREVER_THICK_HIDE = 134403
FOREVER_SHREDDING_ATTACKS = 134406

CLASSIC_FOREVER_ENCHANT_SLOTS = (CLASSIC_ERA_ENCHANT_SLOTS + ['neck']).freeze
