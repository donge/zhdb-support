# zhdb-support

Small, database-independent support modules used by zhdb:

- `btree` — generic in-memory B-tree
- `lz4` — LZ4 block codec
- `regex` — regular-expression engine
- `tls` — minimal TLS client
- `mutex_alloc` — allocator serialization wrapper
- `geometry` — PostgreSQL-style point/box/path/line/circle parsing and formatting
- `json` — JSON scanner, canonicalizer and string escaping
- `net` — MAC address parsing/formatting
- `uuid` — UUID parse/format/extract helpers
- `hex` — hex nibble decoding shared by UUID/MAC parsers
- `csv` — COPY/CSV record scanner
- `datetime` — timestamp/date/time/interval parsing and formatting
- `text` — UTF-8 codepoint iteration and case mapping
- `decimal` — fixed-point decimal parsing/formatting

These modules intentionally have no dependency on the zhdb engine, SQL
layer, storage format or catalog.
