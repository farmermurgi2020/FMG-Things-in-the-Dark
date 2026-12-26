-- FMG Things in the Dark: MIMIC RISK TEST (RM-28). TEST CODE, written by tools/make-mimic-probe-moves.js, don't edit.
-- Where the Mimic is in each frame of its leap (share of the way to the player) and when it is thrown off (share of the whole throw).
FMGThingsInTheDark = FMGThingsInTheDark or {}
FMGThingsInTheDark.MimicProbeTravel = {
    leap = { 0.0000, 0.0040, 0.0147, 0.0303, 0.0487, 0.0740, 0.1144, 0.1661, 0.2248, 0.2862, 0.3461, 0.4001, 0.4440, 0.4734, 0.4842 },
    land = { 0.4842, 0.5132, 0.5746, 0.6304, 0.6753, 0.7210, 0.7747, 0.8367, 0.8951, 0.9390, 0.9773, 0.9992, 1.0000, 1.0000, 1.0000 },
    off = { 0.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.0000, 0.0083, 0.0343, 0.0691, 0.1171, 0.1846, 0.2618, 0.3389, 0.4108, 0.4867, 0.5630, 0.6348, 0.6971, 0.7512, 0.8037, 0.8508, 0.8884, 0.9124, 0.9286, 0.9438, 0.9579, 0.9705, 0.9812, 0.9899, 0.9960, 0.9994, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000, 1.0000 },
}
