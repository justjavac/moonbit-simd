///|
/// Minimum LZ4 match length in bytes (`MINMATCH` in `lib/lz4.c`).
const MIN_MATCH : Int32 = 4

///|
/// Minimum number of trailing literal bytes after the last match (`LASTLITERALS`).
const LAST_LITERALS : Int32 = 5

///|
/// Minimum distance in uncompressed bytes from a match start to input end (`MFLIMIT`).
const MF_LIMIT : Int32 = 12

///|
/// Smallest input size (`MF_LIMIT + 1` = `LZ4_minLength`) that may contain a match.
const MIN_INPUT_FOR_MATCH : Int32 = 13

///|
/// Largest representable match offset in the LZ4 block format (`LZ4_DISTANCE_MAX`).
const MAX_DISTANCE : Int32 = 65535

///|
/// Largest input byte count accepted by upstream (`LZ4_MAX_INPUT_SIZE`).
const MAX_INPUT_SIZE : Int32 = 0x7E000000

///|
/// Largest `acceleration` before clamping (`LZ4_ACCELERATION_MAX` in `lib/lz4.c`).
const ACCELERATION_MAX : Int32 = 65537

///|
/// Upper bound (`LZ4_64Klimit` = 65536 + `MF_LIMIT` - 1) for the small-table mode.
const SMALL_TABLE_LIMIT : Int32 = 65547

///|
/// Base-2 logarithm of hash table entries for large inputs (`LZ4_HASHLOG`).
const HASH_LOG_LARGE : Int32 = 12

///|
/// Skip-search shift trigger (`LZ4_skipTrigger` = 6 in `lib/lz4.c`).
const SKIP_TRIGGER : Int32 = 6
