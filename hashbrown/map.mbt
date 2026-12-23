// SwissTable hash map structure and public operations, adapted from
// hashbrown 0.17.2 (`src/raw.rs`, `src/map.rs`, `src/table.rs`).
//
// SAFETY NOTE for unchecked array accesses in this file:
// `buckets` is a power of two `>= 16`, `bucket_mask == buckets - 1`, and
// `growth_limit == (buckets / 8) * 7 < buckets`. `ctrl` has length
// `buckets + 16` (`ctrl.length()`), and `slots` has length `buckets`.
// Indices derived via `& bucket_mask` lie in `0..bucket_mask`, so masked
// bucket indices are valid for both `ctrl` and `slots`, and group loads at
// `pos` in `0..=bucket_mask` read `pos..pos+16` inside `0..=buckets+14`,
// strictly within `ctrl`'s `buckets + 16` bytes. Every write to `ctrl` for
// real bucket `0 <= index < buckets` goes through `set_ctrl` (or fills the
// entire `ctrl` with `TAG_EMPTY` on creation/rehash/clear), so the mirrored
// tail `ctrl[buckets + i] == ctrl[i]` for `i` in `0..16` is always exact.

///|
/// A mutable SwissTable hash map with 16-byte SIMD control groups.
///
/// The map maps unique keys of type `K` (requiring `Hash + Eq`) to values of
/// type `V`. Keys that compare equal must hash equally (`Hash` consistent
/// with `Eq`); violating this may cause lookups to miss existing entries.
/// Assignment (`let other = map`) aliases the same mutable map: mutations
/// through one handle are visible through all aliases. Call `copy()` to get
/// an independent map with its own `ctrl` and `slots` storage.
///
/// The table uses SwissTable group probing with triangular probe sequences,
/// `7/8` maximum load factor (including tombstones), power-of-two bucket
/// counts `>= 16`, and a 16-byte mirrored tail of control bytes. Removal
/// marks buckets `DELETED` (`0x80`) tombstones; tombstones are reused on
/// insert or cleaned up by rehash when inserting into an `EMPTY` bucket at
/// zero remaining growth budget. `clear()` retains the current bucket
/// count and resets all control bytes to `EMPTY`.
///
/// `simd` policy is fixed at construction and preserved by `copy()` and
/// `clear()`: `simd=true` uses `V128` group matching on `native` and `wasm`,
/// and the scalar 16-byte group loop on `wasm-gc` and `js`. `simd=false`
/// always scans groups with the scalar loop. Both modes share identical
/// probe positions and insertion rules.
struct HashMap[K, V] {
  mut ctrl : FixedArray[Byte]
  mut slots : Array[(K, V)?]
  mut size : Int32
  mut tombstones : Int32
  mut buckets : Int32
  mut bucket_mask : Int32
  mut growth_limit : Int32
  simd : Bool
}

///|
/// Writes a control byte and maintains the mirrored tail byte when `index < 16`
/// (branchy form of `raw.rs:2571` `RawTableInner::set_ctrl` for `buckets >= 16`).
/// Caller ensures `0 <= index < buckets` (`= bucket_mask + 1`).
#inline
#borrow(self)
fn[K, V] HashMap::set_ctrl(
  self : HashMap[K, V],
  index : Int32,
  tag : Byte,
) -> Unit {
  self.ctrl[index] = tag
  if index < GROUP_WIDTH {
    self.ctrl[self.buckets + index] = tag
  }
}

///|
/// Remaining number of full buckets that can be created by consuming `EMPTY`
/// slots before reaching `growth_limit` (`raw.rs` `growth_left`).
/// Equals `growth_limit - (size + tombstones)` under our tombstone policy.
#inline
#borrow(self)
fn[K, V] HashMap::growth_left(self : HashMap[K, V]) -> Int32 {
  self.growth_limit - (self.size + self.tombstones)
}

///|
/// Creates an empty SwissTable `HashMap` with bucket count sized for
/// `capacity` expected entries and the requested `simd` policy.
///
/// Parameters:
///
/// * `capacity` : expected number of entries to hold without growing
///   (a load-factor-adjusted hint, not a bucket count). Buckets are sized as
///   the smallest power of two `>= 16` with `(buckets / 8) * 7 >= capacity`
///   for `capacity >= 15`, and `16` buckets (14-entry growth limit) otherwise.
///   Negative `capacity` is clamped to `0` (so it creates the minimum
///   16-bucket table). If the requested table would need more than `2^30`
///   buckets, `new` aborts with a capacity overflow.
/// * `simd` : when `true`, group matching uses 16-lane `V128` intrinsics
///   (`i8x16_eq` + `i8x16_bitmask` and sign-bit `i8x16_bitmask`) on `native`
///   and `wasm`; on `wasm-gc` and `js` it falls back to the scalar 16-byte
///   loop. When `false`, the scalar 16-byte group loop is used on all backends.
///
/// Construction itself imposes no trait bounds on `K`/`V`; methods that probe
/// (`get`, `contains`, `set`, `remove`) require `K : Hash + Eq`, and equal keys
/// must produce equal `hash()` values and satisfy `Eq` (violating this can cause
/// duplicate keys or missed lookups). Hashing uses `K.hash()` from `Hash`,
/// post-mixed with `(x * 0x9E3779B1) ^ (x >> 16)`. Core's `Hash::hash` uses a
/// process-wide seed on `native`/`js` and `0` on Wasm targets, so slot positions
/// are deterministic within a process but not necessarily across runs on
/// `native`/`js`. Hash-flooding note: `K`'s `Hash` quality and seed policy (not a
/// per-map secret key) determine resistance to adversarial collisions, like
/// `core/hashmap`.
///
/// Returns a new map owned by the caller; there are no external aliases.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[String, Int32] = @hashbrown.HashMap::new(
///     capacity=32,
///   )
///   assert_true(map.is_empty())
///   assert_eq(map.length(), 0)
/// }
/// ```
pub fn[K, V] HashMap::new(
  capacity~ : Int32 = 16,
  simd~ : Bool = true,
) -> HashMap[K, V] {
  let cap = if capacity < 0 { 0 } else { capacity }
  let buckets = capacity_to_buckets(cap)
  {
    ctrl: FixedArray::make(buckets + GROUP_WIDTH, TAG_EMPTY),
    slots: Array::make(buckets, None),
    size: 0,
    tombstones: 0,
    buckets,
    bucket_mask: buckets - 1,
    growth_limit: bucket_mask_to_capacity(buckets),
    simd,
  }
}

///|
/// Rebuilds the table into fresh `ctrl` and `slots` arrays with `new_buckets`
/// buckets, dropping all `DELETED` tombstones (`tombstones = 0`) and
/// reinserting every live `(key, value)` pair.
///
/// Caller guarantees `new_buckets` is a power of two `>= 16` and
/// `self.size < bucket_mask_to_capacity(new_buckets)` so every live entry
/// finds an `EMPTY` slot without recursive growth. Live keys keep their
/// stored key handles and values.
#borrow(self)
fn[K : Hash, V] HashMap::rehash(
  self : HashMap[K, V],
  new_buckets : Int32,
) -> Unit {
  let old_ctrl = self.ctrl
  let old_slots = self.slots
  let old_buckets = self.buckets
  self.ctrl = FixedArray::make(new_buckets + GROUP_WIDTH, TAG_EMPTY)
  self.slots = Array::make(new_buckets, None)
  self.buckets = new_buckets
  self.bucket_mask = new_buckets - 1
  self.growth_limit = bucket_mask_to_capacity(new_buckets)
  self.size = 0
  self.tombstones = 0
  for i in 0..<old_buckets {
    if tag_is_full(old_ctrl.unsafe_get(i)) &&
      old_slots.unsafe_get(i) is Some((key, value)) {
      let mixed = hash_key(key)
      let tag = tag_of_hash(mixed)
      let home = home_of_hash(mixed, self.bucket_mask)
      let index = self.find_insert_index_dispatch(home, self.simd)
      self.set_ctrl(index, tag)
      self.slots.unsafe_set(index, Some((key, value)))
      self.size += 1
    }
  }
}

///|
/// Retrieves the value associated with `key`, or `None` if absent.
///
/// Probes groups along the triangular `probe_seq` starting at `h1 = mixed & bucket_mask`,
/// testing full buckets whose 7-bit `h2` fingerprint equals the key's tag and
/// stopping after the first group containing an `EMPTY` bucket. Returns a new
/// `Some(value)` wrapper or `None` and does not mutate the map (aliased maps
/// see no change). Does not abort on missing keys.
///
/// SIMD behavior follows `self.simd`: `simd=true` matches `h2` tags with
/// `V128` (`i8x16_eq` + `i8x16_bitmask`) on `native`/`wasm` and scalar lanes on
/// `wasm-gc`/`js`; `simd=false` uses scalar lanes everywhere.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[Int32, String] = @hashbrown.HashMap::new()
///   map.set(7, "seven")
///   assert_eq(map.get(7), Some("seven"))
///   assert_eq(map.get(8), None)
/// }
/// ```
pub fn[K : Hash + Eq, V] HashMap::get(self : HashMap[K, V], key : K) -> V? {
  let mixed = hash_key(key)
  let tag = tag_of_hash(mixed)
  let home = home_of_hash(mixed, self.bucket_mask)
  let index = self.find_bucket_dispatch(key, tag, home, self.simd)
  guard index >= 0 else { return None }
  guard self.slots.unsafe_get(index) is Some((_, value)) else { return None }
  Some(value)
}

///|
/// Returns whether `key` is present in the map without building an `Option[V]`
/// result wrapper around the value.
///
/// Performs the same group probe as `get()` and returns `true` on the first
/// matching key, `false` when a group with `EMPTY` is reached without a match.
/// Non-allocating with respect to map results (hashing via `key.hash()` may
/// allocate a `Hasher` for custom `Hash` implementations that rely on the
/// trait's default `hash` method) and never mutates the map. Backend SIMD
/// policy is identical to `get()`.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[Int32, Int32] = @hashbrown.HashMap::new()
///   map.set(1, 10)
///   assert_true(map.contains(1))
///   assert_false(map.contains(2))
/// }
/// ```
pub fn[K : Hash + Eq, V] HashMap::contains(
  self : HashMap[K, V],
  key : K,
) -> Bool {
  let mixed = hash_key(key)
  let tag = tag_of_hash(mixed)
  let home = home_of_hash(mixed, self.bucket_mask)
  self.find_bucket_dispatch(key, tag, home, self.simd) >= 0
}

///|
/// Inserts `key` with `value` or updates the value of an equal existing key.
///
/// Semantics:
/// - If an equal key already exists (checked across all groups up to the first
///   group with an `EMPTY` bucket before choosing an insertion slot, so a
///   tombstone never causes duplicate insertion), only the value is replaced:
///   the originally stored key handle is kept (like upstream `map.rs:1814`
///   `insert` and core `HashMap::set`), `length()` is unchanged, and no growth
///   or rehash is triggered by overwrites.
/// - If `key` is absent, inserts into the first reusable `DELETED` or `EMPTY`
///   slot along `probe_seq` before the terminating `EMPTY` group. Reusing a
///   `DELETED` slot decrements `tombstones` and does not consume `EMPTY`
///   budget (`size + tombstones` is unchanged).
/// - If inserting a new entry into an `EMPTY` slot would exceed the `7/8` load
///   budget (`growth_left == 0`), the map first rebuilds without tombstones:
///   at the same bucket count when `size + 1 <= growth_limit / 2` (tombstone
///   cleanup, like upstream `reserve_rehash_inner` `rehash_in_place`), otherwise
///   resizing to accommodate `max(size + 1, growth_limit + 1)` entries at
///   `7/8` load (doubling bucket count on full tables).
///
/// Mutates shared map state (visible through all aliases of `self`). Never
/// raises. SIMD group matching policy is identical to `get()`. If `Hash` and
/// `Eq` disagree, equal keys with different hashes may be stored separately.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[String, Int32] = @hashbrown.HashMap::new()
///   map.set("a", 1)
///   map.set("a", 2)
///   assert_eq(map.length(), 1)
///   assert_eq(map.get("a"), Some(2))
/// }
/// ```
pub fn[K : Hash + Eq, V] HashMap::set(
  self : HashMap[K, V],
  key : K,
  value : V,
) -> Unit {
  let mixed = hash_key(key)
  let tag = tag_of_hash(mixed)
  let home = home_of_hash(mixed, self.bucket_mask)
  let found_or_slot = self.find_or_insert_dispatch(key, tag, home, self.simd)
  if found_or_slot >= 0 {
    if self.slots.unsafe_get(found_or_slot) is Some((stored_key, _)) {
      self.slots.unsafe_set(found_or_slot, Some((stored_key, value)))
    }
    return
  }
  let mut index = -found_or_slot - 1
  if self.growth_left() == 0 && tag_is_empty(self.ctrl.unsafe_get(index)) {
    // `raw.rs:1041` + `reserve_rehash_inner` (`raw.rs:2763`): replacing an
    // `EMPTY` slot needs growth budget; replacing `DELETED` does not.
    if self.size + 1 <= self.growth_limit / 2 {
      self.rehash(self.buckets)
    } else {
      let required = (self.size + 1).max(self.growth_limit + 1)
      self.rehash(capacity_to_buckets(required))
    }
    let new_home = home_of_hash(mixed, self.bucket_mask)
    index = self.find_insert_index_dispatch(new_home, self.simd)
  }
  if !tag_is_empty(self.ctrl.unsafe_get(index)) {
    // Replacing a `DELETED` tombstone: `size + tombstones` is unchanged.
    self.tombstones -= 1
  }
  self.set_ctrl(index, tag)
  self.slots.unsafe_set(index, Some((key, value)))
  self.size += 1
}

///|
/// Removes the entry for `key` if present; a missing key is a no-op.
///
/// On a hit, sets the bucket control byte to `DELETED` (`0x80`), sets
/// `slots[index]` to `None` (releasing key/value references for GC), decrements
/// `size`, and increments `tombstones`. Under this simple pure-tombstone policy
/// `remove` never creates a new `EMPTY` control byte (unlike upstream's
/// group-empty optimization in `raw.rs:3231`), so no existing probe chain can
/// lose its terminating `EMPTY` group and lookups are provably unaffected.
/// `size + tombstones` stays `<= growth_limit < buckets`, leaving at least
/// `buckets / 8` `EMPTY` buckets so absent-key probes always terminate.
/// Tombstones are cleaned up by subsequent inserts/rehashes or `clear()`.
///
/// Mutates shared aliases. Does not shrink bucket count. `get` and `contains`
/// never observe tombstones as present.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[Int32, String] = @hashbrown.HashMap::new()
///   map.set(1, "one")
///   map.remove(1)
///   map.remove(99)
///   assert_eq(map.length(), 0)
///   assert_eq(map.get(1), None)
/// }
/// ```
pub fn[K : Hash + Eq, V] HashMap::remove(self : HashMap[K, V], key : K) -> Unit {
  let mixed = hash_key(key)
  let tag = tag_of_hash(mixed)
  let home = home_of_hash(mixed, self.bucket_mask)
  let index = self.find_bucket_dispatch(key, tag, home, self.simd)
  if index < 0 {
    return
  }
  self.set_ctrl(index, TAG_DELETED)
  self.slots.unsafe_set(index, None)
  self.size -= 1
  self.tombstones += 1
}

///|
/// Returns the number of entries currently in the map (excluding tombstones).
///
/// Constant-time read of `size`. Does not allocate or mutate the map, and
/// behaves identically on all backends and for both `simd` settings.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[Int32, Int32] = @hashbrown.HashMap::new()
///   assert_eq(map.length(), 0)
///   map.set(5, 50)
///   assert_eq(map.length(), 1)
/// }
/// ```
pub fn[K, V] HashMap::length(self : HashMap[K, V]) -> Int32 {
  self.size
}

///|
/// Returns `true` when the map contains zero entries (`size == 0`).
///
/// Note that a map with `is_empty() == true` may still hold internal
/// `DELETED` tombstones until subsequent inserts or `clear()`. Constant-time,
/// non-mutating, and identical across backends and `simd` settings.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[Int32, Int32] = @hashbrown.HashMap::new()
///   assert_true(map.is_empty())
///   map.set(1, 1)
///   assert_false(map.is_empty())
/// }
/// ```
pub fn[K, V] HashMap::is_empty(self : HashMap[K, V]) -> Bool {
  self.size == 0
}

///|
/// Removes all entries and resets all tombstones, keeping current capacity
/// and the `simd` policy.
///
/// Fills the entire control array (including its mirrored tail) with `EMPTY`
/// (`0xFF`) and all `buckets` slots with `None` (releasing key/value references),
/// sets `size = 0` and `tombstones = 0`, and keeps `buckets`, `bucket_mask`, and
/// `growth_limit` unchanged so subsequent inserts reuse the existing bucket
/// count without shrinking (matching upstream `RawTable::clear` retaining
/// backing allocation, `raw.rs:834`). Runs in `O(buckets)` time even when the
/// map is already empty of full entries. Mutates all aliases of `self`;
/// independent maps created with `copy()` are unaffected.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[Int32, Int32] = @hashbrown.HashMap::new()
///   map.set(1, 10)
///   let snapshot = map.copy()
///   map.clear()
///   assert_true(map.is_empty())
///   assert_eq(map.get(1), None)
///   assert_eq(snapshot.get(1), Some(10))
/// }
/// ```
pub fn[K, V] HashMap::clear(self : HashMap[K, V]) -> Unit {
  self.ctrl.fill(TAG_EMPTY)
  for i in 0..<self.buckets {
    self.slots.unsafe_set(i, None)
  }
  self.size = 0
  self.tombstones = 0
}

///|
/// Returns an independent map with the same entries, bucket count, tombstone
/// state, and `simd` policy.
///
/// Deep-copies table storage: a new `ctrl` `FixedArray` and a new `slots` `Array`
/// are allocated, while keys and values themselves are shallow-copied (for
/// reference-typed `K` or `V`, both maps refer to the same key/value objects,
/// matching core `HashMap::copy`). Mutating the returned map (`set`, `remove`,
/// `clear`, growth/rehash) never affects `self` or its other aliases, and vice
/// versa. Preserves `simd` policy flag; hashing continues to use `key.hash()`
/// (process-wide seed on native/js, `0` on Wasm), so hashes remain consistent
/// between original and copy. Runs in `O(buckets)` time.
///
/// ```mbt check
/// test {
///   let map : @hashbrown.HashMap[String, Int32] = @hashbrown.HashMap::new()
///   map.set("k", 1)
///   let clone = map.copy()
///   clone.set("k", 2)
///   clone.set("other", 3)
///   assert_eq(map.get("k"), Some(1))
///   assert_eq(map.get("other"), None)
///   assert_eq(clone.get("k"), Some(2))
/// }
/// ```
pub fn[K, V] HashMap::copy(self : HashMap[K, V]) -> HashMap[K, V] {
  {
    ctrl: self.ctrl.copy(),
    slots: self.slots.copy(),
    size: self.size,
    tombstones: self.tombstones,
    buckets: self.buckets,
    bucket_mask: self.bucket_mask,
    growth_limit: self.growth_limit,
    simd: self.simd,
  }
}
