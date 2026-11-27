# zhdb-support

Small, database-independent support modules used by zhdb:

- `btree` — generic in-memory B-tree
- `lz4` — LZ4 block codec
- `regex` — regular-expression engine
- `tls` — minimal TLS client
- `mutex_alloc` — allocator serialization wrapper

These modules intentionally have no dependency on the zhdb engine, SQL
layer, storage format or catalog.
