///|
/// Upstream `kBlockSize`: uncompressed fragment byte length (`1 << 16`).
const BLOCK_SIZE : Int32 = 65536

///|
/// Upstream `kInputMarginBytes`: bytes near fragment end excluded from match probing.
const INPUT_MARGIN : Int32 = 15

///|
/// Upstream `kMinHashTableBits`: minimum hash table size base-2 logarithm (`8` = 256 entries).
const MIN_HASH_BITS : Int32 = 8

///|
/// Upstream `kMaxHashTableBits`: maximum hash table size base-2 logarithm (`15` = 32768 entries).
const MAX_HASH_BITS : Int32 = 15

///|
/// Minimum hash table entry count (`1 << MIN_HASH_BITS` = 256).
const MIN_HASH_TABLE_SIZE : Int32 = 1 << MIN_HASH_BITS

///|
/// Maximum hash table entry count (`1 << MAX_HASH_BITS` = 32768).
const MAX_HASH_TABLE_SIZE : Int32 = 1 << MAX_HASH_BITS

///|
/// Upstream `TableEntry` multiplicative Knuth hash constant `kMagic`.
const HASH_MAGIC : UInt32 = 0x1E35A7BDU

///|
/// Largest input byte count `n` with `32 + n + n / 6 <= 2^31 - 1` (`0x6DB6DB52` = 1840700242),
/// keeping `compress_bound` and output buffer lengths inside positive `Int32`.
const MAX_INPUT_SIZE : Int32 = 0x6DB6DB52

///|
/// Conservative per-compressed-byte output expansion bound (`64 / 3 < 22`) used only to
/// reject impossible declared lengths before allocating the output buffer.
const MAX_EXPANSION : UInt64 = 22
