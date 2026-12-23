# justjavac/hashbrown

A pure MoonBit port of the SwissTable SIMD hash map design from Rust
[`hashbrown` 0.17.2](https://github.com/rust-lang/hashbrown/tree/838464314d0fac9e797c9dc1da99e5a4c07c54ae)
(pinned revision `838464314d0fac9e797c9dc1da99e5a4c07c54ae`, originally dual-licensed
`MIT OR Apache-2.0`; this port uses the MIT option, see `LICENSE`).

The module implements a mutable generic hash map `HashMap[K, V]` for keys of type
`K : Hash + Eq` using 16-byte control groups, 7-bit hash fingerprint tags, and
triangular group probing. On `native` and `wasm`, `simd=true` executes `V128`
group kernels (`i8x16_eq` + `i8x16_bitmask` and sign-bit `i8x16_bitmask`) ported
from SSE2 `Group` operations; all other group paths run a scalar 16-byte loop
with identical probe positions and results.

## Upstream provenance and ported files

Upstream sources are from `hashbrown` 0.17.2 (Rust) at revision
`838464314d0fac9e797c9dc1da99e5a4c07c54ae`. All code is pure MoonBit (no FFI,
no C/Rust stubs) using `moonbitlang/core/simd` and standard traits.

- `src/control/tag.rs` — control byte values: `Tag::EMPTY = 0xFF`,
  `Tag::DELETED = 0x80`, full tags `0x00..=0x7F` (`Tag::full` keeps top 7 hash
  bits, top bit always clear), `Tag::is_full` and `Tag::is_special` (sign-bit
  classification).
- `src/control/bitmask.rs` — `BitMask` iteration: `lowest_set_bit` via trailing
  zero count (`ctz`) and `remove_lowest_bit` via `mask & (mask - 1)` on `Int32`
  masks with 16 significant bits (`sse2.rs` `BitMaskWord = u16`, `BITMASK_STRIDE = 1`).
- `src/control/group/sse2.rs` — `Group` of 16 control bytes:
  - `match_tag(tag)` = `i8x16_bitmask(i8x16_eq(group, i8x16_splat(tag)))`
    (ports `_mm_cmpeq_epi8` + `_mm_movemask_epi8`, SSE2 `pcmpeqb` + `pmovmskb` —
    no SSSE3 shuffle/swizzle is used).
  - `match_empty()` = `match_tag(TAG_EMPTY)` (ports `sse2.rs` `match_empty`
    which delegates to `match_tag(Tag::EMPTY)`).
  - `match_empty_or_deleted()` = `i8x16_bitmask(group)` (ports `_mm_movemask_epi8`
    directly: full tags have high bit `0`, while both `EMPTY = 0xFF` and
    `DELETED = 0x80` have high bit `1`).
  - Only these three group matchers are needed by lookup/insert/remove probes;
    upstream's `convert_special_to_empty_and_full_to_deleted` is tied to the
    group-empty removal optimization, which this port intentionally omits (see
    tombstone policy below).
- `src/raw.rs` — `h1` (`hash & bucket_mask`), `ProbeSeq` triangular probe stepping
  (`src/raw.rs:66-93`, `probe_seq` at `src/raw.rs:2455`), `capacity_to_buckets`
  (`src/raw.rs:104`) and `bucket_mask_to_capacity` (`src/raw.rs:182`),
  `find_inner` (`src/raw.rs:2015`), `find_or_find_insert_index_inner`
  (`src/raw.rs:1802`), `find_insert_index` and `find_insert_index_in_group`
  (`src/raw.rs:1958`, `src/raw.rs:1755`), branchless `set_ctrl` mirror
  (`src/raw.rs:2571`, written as the equivalent `index < 16` branch), `insert`
  load-factor/rehash guard (`src/raw.rs:1027-1050`), `reserve_rehash_inner`
  tombstone-cleanup vs resize choice (`src/raw.rs:2763`), rebuild-in-place
  rehash semantics, and `clear` backing retention (`src/raw.rs:834`).
  Upstream `fix_insert_index` (`src/raw.rs:1716`) is omitted because it only
  adjusts false-positive slots for tables with fewer than 16 buckets and this
  port enforces `buckets >= 16`.
- `src/map.rs` — map-level `insert` (`src/map.rs:1806`) semantics: on an equal
  existing key, replace only the value and keep the stored key handle; on a
  new key, insert at the found slot. `get`/`contains`/`remove`/`clear`/`copy`
  behavior matches `core/hashmap` conventions and the documented contracts below.

## Installation and import

Add the package to your module:

```sh
moon add justjavac/hashbrown
```

Import in `moon.pkg`:

```mbt nocheck
import {
  "justjavac/hashbrown",
}
```

Production code imports only `"moonbitlang/core/simd"` (experimental package
acknowledged via `allow-experimental-packages` in the library's `moon.pkg`).

## API

`HashMap[K, V]` is an opaque exported struct (`type HashMap[K, V]` in the
generated interface) whose methods are generic over `K` and `V`. Public sizes
and counts use `Int32`. No method raises a MoonBit exception (`raise`); the only
failure abort is capacity overflow when constructing or growing a map that
would exceed `2^30` buckets (`set` can reach this when a full maximum-size table
inserts into a fresh `EMPTY` slot).

| Method | Signature | Semantics |
| --- | --- | --- |
| `HashMap::new` | `pub fn[K, V] HashMap::new(capacity~ : Int32 = 16, simd~ : Bool = true) -> HashMap[K, V]` | Empty map sized for `capacity` expected entries at `7/8` load (`buckets` = smallest power of two `>= 16` with `(buckets/8)*7 >= capacity` for `capacity >= 15`, else `16` buckets with limit `14`). Negative `capacity` clamps to `0` (16 buckets). `simd` is fixed for the map's lifetime (preserved by `copy` and `clear`). |
| `get` | `pub fn[K : Hash + Eq, V] HashMap::get(self : HashMap[K, V], key : K) -> V?` | Returns `Some(value)` for the matching key, `None` if absent. Non-mutating. |
| `contains` | `pub fn[K : Hash + Eq, V] HashMap::contains(self : HashMap[K, V], key : K) -> Bool` | Returns `true`/`false` via the same probe as `get` without constructing an `Option[V]` result wrapper. Non-mutating. |
| `set` | `pub fn[K : Hash + Eq, V] HashMap::set(self : HashMap[K, V], key : K, value : V) -> Unit` | Inserts a new entry or overwrites `value` of an equal existing key. On overwrite the originally stored key handle is kept (like upstream `map.rs:1814` and core `HashMap::set`) and `length()` is unchanged; overwrites never grow the table. |
| `remove` | `pub fn[K : Hash + Eq, V] HashMap::remove(self : HashMap[K, V], key : K) -> Unit` | Removes a matching key if present (no-op if absent). Marks the bucket `DELETED` (`0x80`), sets `slots[i]` to `None`, decrements `size` and increments `tombstones`. Does not shrink buckets. |
| `length` | `pub fn[K, V] HashMap::length(self : HashMap[K, V]) -> Int32` | Number of live entries (`size`, excludes tombstones). Constant time. |
| `is_empty` | `pub fn[K, V] HashMap::is_empty(self : HashMap[K, V]) -> Bool` | `size == 0`. A map with `is_empty() == true` may still have internal tombstones until reused or cleared. Constant time. |
| `clear` | `pub fn[K, V] HashMap::clear(self : HashMap[K, V]) -> Unit` | Fills all control bytes (including mirror) with `EMPTY` and slots with `None`, resets `size = 0` and `tombstones = 0`, keeps current bucket count and `simd` flag (`O(buckets)`). |
| `copy` | `pub fn[K, V] HashMap::copy(self : HashMap[K, V]) -> HashMap[K, V]` | Independent map with fresh `ctrl` and `slots` arrays, preserving entries, bucket count, tombstone state, and `simd`. Keys and values themselves are shallow-copied (shared if reference types). |

## Usage

```mbt nocheck
import {
  "justjavac/hashbrown",
}

fn example() -> Unit {
  let map : @hashbrown.HashMap[String, Int] = @hashbrown.HashMap::new(
    capacity=128,
    simd=true,
  )
  map.set("alpha", 1)
  map.set("beta", 2)
  map.set("alpha", 10) // overwrites value, length stays 2
  let hit = map.get("alpha") // Some(10)
  let has_beta = map.contains("beta") // true
  map.remove("beta") // tombstone at beta's bucket; beta becomes None
  let independent = map.copy()
  independent.clear() // does not clear `map`
  ignore(hit)
  ignore(has_beta)
}
```

## State, ownership, and aliasing

`HashMap[K, V]` is a MoonBit `struct` with reference semantics and private fields:

- `let b = a` (or passing `a` to a function) aliases the same table: `set`,
  `remove`, and `clear` through any alias mutate what every other alias observes.
- `copy()` allocates independent `ctrl` (`FixedArray[Byte]`) and `slots`
  (`Array[(K, V)?]`) arrays, so subsequent `set`/`remove`/`clear`/rehash on either
  map never changes the other's entries. Key and value payloads are shallow-copied
  (for `Array`/struct reference values, the inner objects remain shared).
- Stored `Some((k, v))` entries are replaced as whole array elements on `set`,
  `remove`, `copy`, `rehash`, and `clear`; tuples are never mutated in place.
- `slots[i]` is `Some` if and only if `ctrl[i]` is a full tag (`0x00..=0x7F`);
  `slots[i]` is `None` if and only if `ctrl[i]` is `EMPTY` or `DELETED`. Tombstone
  slots do not retain references to removed keys or values (GC can reclaim them).

## SwissTable invariants and policies

### Control array and mirrored tail

`buckets` is always a power of two `>= 16`, and `bucket_mask = buckets - 1`.
`ctrl` is a `FixedArray[Byte]` of length `buckets + 16`. For every `i` in `0..16`,
`ctrl[buckets + i] == ctrl[i]` is maintained automatically by `set_ctrl(index, tag)`:

- `set_ctrl` writes `ctrl[index] = tag` and, when `index < 16`, also writes
  `ctrl[buckets + index] = tag`.
- Whole-table initializations (`new`, `rehash`, `clear`) fill all `buckets + 16`
  bytes with `TAG_EMPTY`, so the mirror starts and stays consistent.

Group probes load 16 control bytes starting at `pos = home` or the next probe
position, where `pos` is **any** bucket offset `0..=bucket_mask` (not rounded
down to multiples of 16). When `pos + 16 > buckets`, lanes beyond `buckets - 1`
read the mirrored bytes at `ctrl[buckets .. buckets + 15]`, which equal the real
buckets `0..14`. Mapping a matching lane `lane` (`0 <= lane < 16`) back to a
bucket uses `index = (pos + lane) & bucket_mask`: since
`pos + lane <= buckets + 14 < 2 * buckets` for every `buckets >= 16`, this `&`
is exact modulo-`buckets` wraparound and never yields an out-of-range bucket.
Loads never read past `ctrl.length() - 1` (`pos + 15 <= buckets + 14`).

### Probe sequence (`probe_seq`)

From `raw.rs:2455` and `ProbeSeq::move_next` (`raw.rs:83`):

- Initial position: `pos = home = h1 & bucket_mask` where `h1` is the low part of
  the mixed 32-bit hash (via `mixed.reinterpret_as_int() & bucket_mask`).
- Initial `stride = 0`. Each group step computes `stride += 16` then
  `pos = (pos + stride) & bucket_mask`, so jumps are `+16, +32, +48, ...`
  bucket offsets (1, 2, 3, ... groups relative to the starting alignment `pos mod 16`).
- Because `buckets` is a power of two, triangular jumps `16 * k*(k+1)/2` visit
  every 16-byte group alignment class of the table before repeating
  (`raw.rs:66-74`, <https://fgiesen.wordpress.com/2015/02/22/triangular-numbers-mod-2n/>).

`get`/`contains` and `set`'s lookup check `match_byte(h2)` set bits in ascending
lane order (`ctz`, then `mask & (mask - 1)`), comparing candidate keys with `==`
(`Eq`), and stop at the first group where `match_empty` is non-empty.
`set` uses upstream's single-pass `find_or_find_insert_index_inner` logic
(`raw.rs:1802`): it remembers the first `EMPTY`/`DELETED` slot seen along the
probe chain, keeps probing past groups that have `DELETED` but no `EMPTY` (so an
existing equal key later in the chain is still found and updated rather than
duplicated), and returns the remembered slot once a group with `EMPTY` is reached.

### Load factor, `growth_limit`, and tombstones

- `growth_limit = (buckets / 8) * 7` (exact integer `7/8` load budget; `14` for
  `16` buckets, `28` for `32`, etc.), ported from `bucket_mask_to_capacity`
  (`raw.rs:182`) since `buckets >= 16` always exceeds upstream's `bucket_mask < 8`
  small-table branch.
- Track `growth_left = growth_limit - (size + tombstones)`. Under our mutation
  rules this equals upstream's `growth_left`:
  - Insert into `EMPTY`: `size` increases by 1, so `size + tombstones` increases
    by 1 and `growth_left` decreases by 1.
  - Insert into `DELETED`: `size` increases by 1 and `tombstones` decreases by 1,
    so `size + tombstones` and `growth_left` are unchanged.
  - Remove (`FULL` -> `DELETED`): `size` decreases by 1 and `tombstones` increases
    by 1, so `size + tombstones` and `growth_left` are unchanged.
  - `clear()` / `rehash`: rebuild with `tombstones = 0` and `size` live entries,
    matching `growth_left = growth_limit - size` (`raw.rs:3020`).
- Pure `DELETED` tombstone policy on remove: unlike upstream `RawTableInner::erase`
  (`raw.rs:3231`), which rewrites a removed slot to `EMPTY` when adjacent groups
  already have enough `EMPTY` lanes (`convert_special_to_empty_and_full_to_deleted`
  path), this port **always** writes `DELETED` on removal and increments
  `tombstones`. Why this is simple and provably correct:
  1. Outside `clear()` and `rehash()`, no operation ever turns a non-`EMPTY` bucket
     into `EMPTY`; `EMPTY` count can only decrease (when `set` consumes an
     `EMPTY` slot). Removing a key can therefore never create an `EMPTY` lane
     that causes another key's lookup to stop its probe early.
  2. `size + tombstones <= growth_limit = 7 * buckets / 8 < buckets` holds after
     every operation, so at least `buckets / 8` (`>= 2`) buckets are always
     `EMPTY`. Every probe for an absent key therefore hits an `EMPTY` group and
     terminates in bounded steps.
  3. Tombstones are bounded in cost and cleaned up lazily (below), and inserting
     into `DELETED` recycles tombstone slots immediately.
- Growth and tombstone cleanup on `set` of an absent key: once the insertion
  slot is chosen, if `growth_left == 0` and the chosen slot is `EMPTY`
  (consuming an `EMPTY` slot needs growth budget, whereas reusing `DELETED`
  needs none — `raw.rs:1036-1046`):
  - If `size + 1 <= growth_limit / 2` (live entries fit comfortably in half the
    load budget, meaning space is locked up by tombstones): rebuild fresh tables
    at the **same** bucket count with zero tombstones (`raw.rs:2763`
    `rehash_in_place` branch, implemented as a clean rebuild into fresh arrays).
  - Otherwise: resize to the smallest power-of-two bucket count `>= 16` whose
    `growth_limit` holds `max(size + 1, growth_limit + 1)` entries at `7/8` load
    (`capacity_to_buckets(max(size + 1, growth_limit + 1))` — doubles bucket
    count when the old table was at its `7/8` limit, `raw.rs:2791`).
  - After rebuilding, insertion slot search restarts on the new control array
    with the same `h2` and new `h1 & new_bucket_mask` (`raw.rs:1045`).
  - Full rebuilds reinsert live `(key, value)` pairs in ascending old bucket
    order into fresh `EMPTY`-initialized arrays, keeping key handles and values.

## Hashing requirements, seed policy, and hash-flooding limits

- Keys must implement `Hash` and `Eq`, and **equal keys must produce equal
  `hash()` values**. `Hash::hash` must be consistent with `Eq`. If `Hash` and
  `Eq` disagree, `get`/`contains`/`remove` can miss an equal stored key and `set`
  can insert duplicate equal keys. `hash()` may return any `Int32` including
  negative values; `.reinterpret_as_uint()` preserves all 32 bits on all targets.
- This port computes `mixed = (x * 0x9E3779B1U) ^ (x >> 16)` where
  `x = key.hash().reinterpret_as_uint()`, then `h1 = mixed.reinterpret_as_int() & bucket_mask`
  and `h2 = ((mixed >> 25) & 0x7FU).to_byte()` (`0x00..=0x7F`, top 7 bits of the
  mixed 32-bit hash, matching `Tag::full` taking top 7 bits of a 32-bit word).
- Seed policy comes from MoonBit core's `Hash::hash` (`builtin/traits.mbt`):
  - For `Bool`, `Bytes`, `Char`, `String`, `StringView`, `Int`/`Int32`,
    `UInt`/`UInt32`, `UInt64`, and `Int64`, core overrides `hash` with inline accumulator
    math that does **not** allocate a `Hasher` per call (verified in core
    `builtin/hasher.mbt`, `bool.mbt`, `bytes.mbt`, `char.mbt` and in generated
    native C calling `Int`/`String` `hash` directly). The accumulator starts
    from core's process-wide `seed`.
  - Types that implement `hash_combine` without overriding `hash` — including
    `Byte`, `Double`, and custom structs implementing only
    `hash_combine` — use the default `Hash::hash` (`traits.mbt:129-133`):
    `let h = Hasher(); h.combine(self); h.finalize()`. `Hasher` is a mutable
    struct `{ mut acc : UInt32 }` with reference semantics (`hasher.mbt:49`),
    so on native this performs one heap allocation per `hash()` call (core's
    own comments at `hasher.mbt:521-527` and `hasher.mbt:583-589` document this
    cost). That cost is paid on every `get`/`contains`/`set`/`remove` key hash
    computation for such key types — in this map and in `core/hashmap` alike.
    Custom `Hash` types can override `hash` to avoid that allocation.
  - Core's `seed` is drawn once per process on `native` (OS randomness via
    `moonbit_rt_get_random_for_hash_seed`) and on `js` (`crypto.getRandomValues`
    with `Math.random` fallback), and is `0` on `wasm` and `wasm-gc`
    (`builtin/hasher.mbt:88-129`). Consequently slot positions are deterministic
    within a process run, may vary across runs on `native`/`js`, and are fixed
    (seed `0`) on Wasm unless the key type supplies its own entropy. There is no
    separate per-map random seed field: all map instances in the same process
    share `key.hash()` outputs, which also makes `copy()` placement-compatible.
    `k.hash()` itself is monomorphized per key type in native C (no per-call
    dictionary dispatch on `Hash`).
  - Hash-flooding resistance for untrusted keys is inherited from `K`'s `Hash`
    implementation and core's process-wide seed policy. On `wasm`/`wasm-gc` the
    default seed is `0` (no per-process randomness), and on all targets this map
    is a deterministic SwissTable without extra SipHash-style keying, so
    attacker-controlled key sets chosen to collide under `K.hash()` can produce
    long probe chains (`O(n)` worst-case per operation when all hashes collide).
    The map intentionally exposes no iterator, so it makes **no** iteration-order
    or entry-order guarantee of any kind.

## Backend portability and `simd` dispatch

`preferred_target` is `"wasm"`, and all four backends (`native`, `wasm`,
`wasm-gc`, `js`) are supported and tested. SIMD files `group_simd.mbt` and
`search_simd.mbt` are compiled only on `native` and `wasm` via `moon.pkg`
`targets`, so scalar-only targets never reference `V128`.

| Backend | `simd = true` | `simd = false` |
| --- | --- | --- |
| `native` | Unaligned 16-byte `V128` load (`@simd.v128_load`) per probe group; `h2` match via `i8x16_eq` + `i8x16_bitmask` (SSE2 `pcmpeqb` + `pmovmskb` on x86 baseline), `match_empty` via `i8x16_eq` splat `0xFF` + `i8x16_bitmask`, `match_empty_or_deleted` via sign-bit `i8x16_bitmask` (SSE2 `pmovmskb`, 1 instruction). Candidate key checks and triangular stepping are scalar. | Scalar loop over the 16 control bytes at `pos` for tag and empty masks; identical probe positions and slot choices. |
| `wasm` (linear-memory Wasm SIMD) | Same `V128` group kernels compiled to Wasm `v128` instructions (`v128.load`, `i8x16.eq`, `i8x16.bitmask`). | Same scalar 16-byte loop as above. |
| `wasm-gc` | `simd` flag is stored and preserved by `copy`/`clear`, but probes execute the scalar 16-byte group loop (no `V128` usage). | Scalar 16-byte group loop. |
| `js` | `simd` flag is stored and preserved, but probes execute the scalar 16-byte group loop (no `V128` usage). | Scalar 16-byte group loop. |

Because the SIMD matchers return exact 16-bit lane equality/sign-bit masks and
scalar matchers compute the identical 16-bit masks over the same bytes with the
same probe sequence and lowest-set-bit iteration order, `simd=true` and
`simd=false` produce identical `ctrl` and `slots` contents step-for-step for the
same key hash sequence and operation sequence on every backend.

## Limits and edge semantics

- Minimum table size is 16 buckets (`growth_limit = 14`); buckets are always a
  power of two. `capacity` is an entry-count hint adjusted for `7/8` load, not a
  raw bucket count. Negative `capacity` is clamped to `0`. Hints that would
  require more than `2^30` buckets abort with `"hashbrown capacity overflow"`.
- Maximum load factor `7/8` (counting `DELETED` tombstones in `size + tombstones`
  until rehash/cleanup) means 12.5% of buckets (`>= 2`) stay `EMPTY` to terminate
  probes. Memory per bucket is one control byte (plus 16 mirror bytes total) and
  one `(K, V)?` slot in an `Array`.
- Worst-case probe length is `O(buckets)` for adversarial `Hash` collisions
  (all keys with identical `hash()` values form one long probe chain, which
  works correctly including through `DELETED` groups with no `EMPTY` group).
- Storage trade-off vs `core/hashmap`: this port keeps only the 7-bit `h2` tag
  in `ctrl` (one byte per bucket plus 16 mirror bytes) and `(K, V)?` slots, like
  upstream hashbrown. `core/hashmap` stores full 32-bit `hash` and `psl` inside
  a heap `Entry` per entry and reuses `Entry` objects (and their cached `hash`)
  during `grow`. Consequently our rebuilds (`rehash`) call `key.hash()` again
  for each live key and allocate fresh `Some((k, v))` slots, whereas core growth
  re-hashes nothing. Group-tag filtering avoids key comparisons and slot loads
  for non-matching tags and probes 16 buckets per vector step; on uniform
  low-collision lookups core's full-hash check, Robin Hood `psl` early exit,
  and 50% load factor (or fixed-entry overhead differences) can make `core`
  competitive or faster on some hit/miss shapes, while SwissTable group probing
  scales much better on heavy tag/bucket collisions. See
  [BENCHMARK.md](BENCHMARK.md) for measured snapshots when published.
- `get` returns `V?` (`Some(value)` / `None`), `remove` returns `Unit`, and
  `set` returns `Unit`; no error type or exception is part of the public API.
- No iterator is exposed; do not rely on any entry or bucket order.

## Verification

Run from the repository root:

```sh
moon check ./hashbrown --target all --deny-warn
moon test ./hashbrown --target all
moon test ./hashbrown --target native --enable-coverage
moon info ./hashbrown
moon fmt ./hashbrown
moon -C benchmarks check hashbrown --target all --deny-warn
moon -C benchmarks test hashbrown --target all
moon -C benchmarks bench --target native --release --no-parallelize -p justjavac/benchmarks/hashbrown
```

See [BENCHMARK.md](BENCHMARK.md) for published benchmark context when generated.

## Performance summary (CI snapshot)

Measured across three OSes and four backends on CI (48 cases per backend, 576 measurements,
attempt 1 on source commit `e5dcc96`). `core` is core `HashMap` created with matching initial
capacity hint (both maps allocate `2N` buckets for these power-of-two `N` values so neither
rehashes during `N` timed inserts). Full tables and run links are in [BENCHMARK.md](BENCHMARK.md)
and `BENCHMARK-DATA.json`.

**Strengths:**
- **Adversarial / collision-heavy buckets (`collide-*`, `hash = id % 16` over 1024 keys):**
  SwissTable's flat 1-byte tags, triangular `probe_seq` cluster skipping, and tag masks beat
  core Robin Hood linear-cluster shifting by large margins: `collide-hit` `best-ours` vs `core`
  medians **~8.8x native, ~9.0x `wasm`**, ~3.2x `wasm-gc`, ~4.5x `js` (~5.4x cross-backend median).
- **SIMD group matching vs our own scalar group loop:** on native/`wasm`, 16-byte `V128`
  control-byte matching beats our scalar 16-byte group scan on multi-group probes — native
  `SIMD/scalar` medians ~2.2x on 16K `int-build`, ~2.6x on 16K `int-miss`, and ~1.3–1.6x on
  lookups (`wasm` ~1.4–1.9x). `wasm-gc`/`js` use scalar group matching (`SIMD/scalar` ~1.0x
  on builds).

**Weak cases and why (hash map layout, not just SIMD):**
- **Uniform-key lookups and builds tie or lose to `core` on native/`wasm`, and lose clearly
  on `wasm-gc`/`js`:** CI `best-ours` vs `core` medians on 16K `Int` keys are **~0.85x `int-hit`
  and ~0.78x `int-miss` on native (~1.00x on 16K `int-build`)**, ~0.81–0.98x on `wasm`, and on
  `wasm-gc`/`js` 16K builds drop to **~0.18x (`wasm-gc`) and ~0.26x (`js`)** with misses at
  **~0.45x / ~0.39x**.
  - Why core wins on uniform keys: core caches full 32-bit `hash` and probe-sequence length
    `psl` inside one `Entry` object and compares full hashes with Robin Hood `i > entry.psl`
    early miss termination, reaching key and value through the `Entry` pointer it already
    loaded. Ours scans `ctrl` tags, then chases a separate `slots` pointer into a heap
    `Some((k, v))` tuple and wraps hits in `Some(value)` — extra pointer indirection and
    per-entry heap tuple allocations that vector tag-matching cannot eliminate.
  - Why builds (and rehash) suffer on `wasm-gc`/`js`: storing only 7-bit tags means resize
    rehashing recomputes hashes from live keys rather than reusing cached full hashes, and
    per-entry `Some((k, v))` tuple allocation plus string hashing dominate small-key/hash
    builds. Without vector group probing on `wasm-gc`/`js`, there is no vector throughput
    benefit to offset those layout/allocation costs, whereas core's compact entry layout
    and allocator behavior excel there.
- Small maps (`N = 64`) mostly insert into group 0, so mask setup and mirror-byte updates are
  fixed overhead for tiny inserts.

## License

MIT (`LICENSE`). This port adapts SwissTable algorithms and control group logic
from `hashbrown` 0.17.2 (Copyright (c) 2016 Amanieu d'Antras, upstream dual license
`MIT OR Apache-2.0`, MIT option chosen) with MoonBit port contributions under
`Copyright (c) 2026 justjavac`. Repository: <https://github.com/rust-lang/hashbrown>,
revision `838464314d0fac9e797c9dc1da99e5a4c07c54ae`.
