# Changelog

## 0.2.0 - 2026-12-29

- Rebuilt the gem around PostgreSQL `bytea` instead of `bit(n)` columns.
- Hex digest values stay lowercase strings in ActiveRecord while PostgreSQL
  stores raw bytes and binary bind parameters.
- Added `Bithex::Type.new(bytes:)` and `bithex :attribute, bytes:` for MD5,
  SHA-1, SHA-256, and arbitrary fixed-length digests.
- Validates exact hex length and format on assignment and serialization;
  normalizes uppercase input; supports `bytea_output` `hex` and `escape`.
- Rejects `bithex` declarations on non-`bytea` columns via
  `ActiveRecord::SerializationTypeMismatch` when the schema loads.
- Requires Ruby 3.3+ and ActiveRecord/Rails 8.0+.
- Added GitHub Actions matrix for Ruby 3.3-4.1 and ActiveRecord 8.0/8.1 with
  PostgreSQL 19, plus local `bin/ci` and gem build smoke checks.
- Reworked README with usage, constraints, compatibility, and measured storage
  and unique-index savings.
