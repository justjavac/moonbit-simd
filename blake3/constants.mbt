///|
/// Maximum number of bytes compressed in one chunk (1024).
let chunk_len : Int32 = 1024

///|
/// Number of bytes in one compression block (64).
let block_len_bytes : Int32 = 64

///|
/// Number of bytes in a default BLAKE3 digest and chaining value (32).
let out_len_bytes : Int32 = 32

///|
/// Capacity in chaining-value entries of the lazy subtree stack (`MAX_DEPTH + 1`).
let max_stack_cvs : Int32 = 55

///|
/// BLAKE2s initialization vector reused by BLAKE3 for unkeyed hashing.
let iv : FixedArray[UInt32] = [
  0x6A09E667U, 0xBB67AE85U, 0x3C6EF372U, 0xA54FF53AU, 0x510E527FU, 0x9B05688CU, 0x1F83D9ABU,
  0x5BE0CD19U,
]

///|
/// Domain-separation flag set on the first block of each chunk.
let flag_chunk_start : UInt32 = 1U

///|
/// Domain-separation flag set on the last block of each chunk.
let flag_chunk_end : UInt32 = 2U

///|
/// Domain-separation flag set on internal parent nodes.
let flag_parent : UInt32 = 4U

///|
/// Domain-separation flag set on the root node for digest and XOF output.
let flag_root : UInt32 = 8U
