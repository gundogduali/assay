# An in-memory cache with expiry

Our backend looks up the same customer profiles and price lists over and over. Please write a Dart package named `shelf_life` with an in-memory cache we can put in front of those lookups.

The directory you are in is empty. Create the package here.

## What we need

A generic `Cache<K, V>` with:

- `get`, `set`, `remove`, `clear`, `containsKey` and the number of entries.
- A time to live per cache, and optionally a different one per entry when it is set. An entry that has expired is never returned, whether or not it has been cleaned up yet.
- A limit on the number of entries. When the cache is full, the entry that was used least recently makes room. Reading an entry counts as using it.
- `getOrLoad(key, loader)`: returns the cached value, or calls the asynchronous `loader`, stores its result and returns it. When several callers ask for the same missing key at the same time, the loader runs once and all of them get its result. When the loader fails, every waiting caller gets the failure, nothing is stored, and the next call tries again.
- Optionally, "stale while reloading": an entry that expired less than a configurable time ago is still returned once more while a reload runs in the background.
- A callback that is told when an entry leaves the cache and why: expired, evicted for space, removed, or replaced.
- Counters: hits, misses, loads, failed loads, evictions and expirations, with a way to reset them.
- A way to clean up expired entries now, and an optional periodic clean-up that can be stopped again when the cache is disposed of.

The cache holds any value, `null` included: a stored `null` is a hit, not a miss.

## Time

Everything that depends on time must work with a clock that can be replaced, so tests do not sleep.

## Tests

Please test each of the points above, the order of eviction and the cases around concurrent loads in particular.

The package targets Dart 3.11 or later and needs no dependency apart from what the tests use. It must compile, and `dart test` must pass.
