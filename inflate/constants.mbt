///|
/// Maximum Huffman code length in RFC 1951 (`MAXBITS` in `inftrees.c`).
const MAXBITS : Int32 = 15

///|
/// One exclusive upper bound helper equal to `MAXBITS + 1` (`16`).
const MAXBITS_END : Int32 = 16

///|
/// `inflate_table` code type for the code-length alphabet (`CODES`).
const KIND_CODES : Int32 = 0

///|
/// `inflate_table` code type for literal/length alphabet (`LENS`).
const KIND_LENS : Int32 = 1

///|
/// `inflate_table` code type for distance alphabet (`DISTS`).
const KIND_DISTS : Int32 = 2

///|
/// Maximum literal/length table entries from zlib `ENOUGH_LENS` (`852` for root 9).
const ENOUGH_LENS : Int32 = 852

///|
/// Maximum distance table entries from zlib `ENOUGH_DISTS` (`592` for root 6).
const ENOUGH_DISTS : Int32 = 592

///|
/// Code-length code permutation order from RFC 1951 §3.2.7 and zlib `inflate.c`.
let cl_order : FixedArray[Int32] = [
  16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15,
]

///|
/// Length base values `lbase[31]` from upstream zlib `inftrees.c` for codes
/// `257..285` plus two `0` slots for reserved codes `286`/`287`.
let lbase : FixedArray[Int32] = [
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83,
  99, 115, 131, 163, 195, 227, 258, 0, 0,
]

///|
/// Length operation codes `lext[31]` from upstream zlib `inftrees.c`
/// (`16 + extra_bits` for codes `257..285`, `203`/`77` invalid markers for `286`/`287`).
let lext_op : FixedArray[Int32] = [
  16, 16, 16, 16, 16, 16, 16, 16, 17, 17, 17, 17, 18, 18, 18, 18, 19, 19, 19, 19,
  20, 20, 20, 20, 21, 21, 21, 21, 16, 203, 77,
]

///|
/// Distance base values `dbase[32]` from upstream zlib `inftrees.c` for codes
/// `0..29` plus two `0` slots for reserved codes `30`/`31`.
let dbase : FixedArray[Int32] = [
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769,
  1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577, 0, 0,
]

///|
/// Distance operation codes `dext[32]` from upstream zlib `inftrees.c`
/// (`16 + extra_bits` for codes `0..29`, `64` invalid markers for `30`/`31`).
let dext_op : FixedArray[Int32] = [
  16, 16, 16, 16, 17, 17, 18, 18, 19, 19, 20, 20, 21, 21, 22, 22, 23, 23, 24, 24,
  25, 25, 26, 26, 27, 27, 28, 28, 29, 29, 64, 64,
]
