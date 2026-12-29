# Project constraints

- Digests are stored as raw PostgreSQL `bytea` bytes and exposed as lowercase
  hex strings in ActiveRecord attributes. Do not reintroduce `bit(n)` storage.
- `Bithex::Type` validates exact hex length and format on assignment and
  serialization, returns `ActiveModel::Type::Binary::Data` so PostgreSQL binds
  binary parameters, and handles both `bytea_output=hex` and `bytea_output=escape`
  text output plus raw `Binary::Data` from dirty tracking.
- ActiveRecord tests require a running PostgreSQL instance;
  `BITHEX_DATABASE_URL` overrides the connection URL in `test/database_helper.rb`.
- Verification gate: `bin/ci`.
