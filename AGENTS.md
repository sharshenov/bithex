# Project constraints

- Digests are stored as raw PostgreSQL `bytea` bytes and exposed as lowercase
  hex strings in ActiveRecord attributes. Do not reintroduce `bit(n)` storage.
- `Bithex::Type` validates exact hex length and format on assignment and
  serialization, returns `Bithex::Type::Data` (a subclass of
  `ActiveModel::Type::Binary::Data`) so PostgreSQL binds binary parameters,
  and handles both `bytea_output=hex` and `bytea_output=escape` text output plus
  raw `Binary::Data` and binary strings from dirty tracking and ActiveRecord
  calculations.
- Bithex type registrations are adapter-agnostic so PostgreSQL-family adapters
  such as PostGIS resolve them.
- The PostgreSQL migration helper (`t.bithex`) delegates to Rails' `column` and
  `check_constraint` primitives. Do not add bithex entries to
  `NATIVE_DATABASE_TYPES`.
- ActiveRecord tests require a running PostgreSQL instance;
  `BITHEX_DATABASE_URL` overrides the connection URL in `test/database_helper.rb`.
- Active Record fixtures load through the schema column type, not `Bithex::Type`;
  fixture values for bithex columns must be raw binary bytes.
- Verification gate: `bin/ci`.
