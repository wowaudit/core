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

# Forever's own Tier 1, not the Classic Era sets of the same name
CLASSIC_FOREVER_TIER_ITEMS_BY_SLOT = {
  '1' => {
    'head'     => [280455, 280877, 280887, 280898, 280904, 280910, 280918, 280924, 280930, 280936, 280937, 280951, 280957, 280963, 280977, 280986, 280992, 280998],
    'shoulder' => [280454, 280876, 280882, 280897, 280903, 280909, 280917, 280923, 280929, 280935, 280942, 280944, 280956, 280962, 280976, 280987, 280993, 280999],
    'chest'    => [280450, 280879, 280883, 280896, 280902, 280908, 280912, 280919, 280928, 280934, 280941, 280950, 280955, 280961, 280974, 280988, 280994, 281000],
    'hands'    => [280451, 280875, 280888, 280893, 280899, 280905, 280913, 280920, 280925, 280931, 280938, 280949, 280952, 280958, 280965, 280991, 280997, 281003],
    'legs'     => [280453, 280872, 280886, 280895, 280901, 280907, 280915, 280922, 280927, 280933, 280940, 280947, 280954, 280960, 280971, 280989, 280995, 281001],
    'feet'     => [280452, 280878, 280889, 280894, 280900, 280906, 280914, 280921, 280926, 280932, 280939, 280945, 280953, 280959, 280967, 280990, 280996, 281002],
  },
}.freeze
