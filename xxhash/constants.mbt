///|
/// `PRIME32_1` from `doc/xxhash_spec.md` (multiplier and final mix prime).
let prime32_1 : UInt32 = 0x9E3779B1U

///|
/// `PRIME32_2` from `doc/xxhash_spec.md` (stripe lane multiplier).
let prime32_2 : UInt32 = 0x85EBCA77U

///|
/// `PRIME32_3` from `doc/xxhash_spec.md` (32-bit tail word multiplier).
let prime32_3 : UInt32 = 0xC2B2AE3DU

///|
/// `PRIME32_4` from `doc/xxhash_spec.md` (32-bit tail multiplier after rotation).
let prime32_4 : UInt32 = 0x27D4EB2FU

///|
/// `PRIME32_5` from `doc/xxhash_spec.md` (short-input initial value and byte prime).
let prime32_5 : UInt32 = 0x165667B1U

///|
/// `PRIME64_1` from `doc/xxhash_spec.md` (64-bit multiplier and merge prime).
let prime64_1 : UInt64 = 0x9E3779B185EBCA87UL

///|
/// `PRIME64_2` from `doc/xxhash_spec.md` (64-bit stripe lane multiplier).
let prime64_2 : UInt64 = 0xC2B2AE3D27D4EB4FUL

///|
/// `PRIME64_3` from `doc/xxhash_spec.md` (64-bit avalanche and 4-byte tail prime).
let prime64_3 : UInt64 = 0x165667B19E3779F9UL

///|
/// `PRIME64_4` from `doc/xxhash_spec.md` (64-bit merge and tail additive prime).
let prime64_4 : UInt64 = 0x85EBCA77C2B2AE63UL

///|
/// `PRIME64_5` from `doc/xxhash_spec.md` (short-input initial value and byte prime).
let prime64_5 : UInt64 = 0x27D4EB2F165667C5UL

///|
/// Byte width of one XXH32 stripe (four 32-bit lanes).
const XXH32_STRIPE_BYTES : Int32 = 16

///|
/// Byte width of one XXH64 stripe (four 64-bit lanes).
const XXH64_STRIPE_BYTES : Int32 = 32
