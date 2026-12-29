# Changelog

## 0.2.0 - 2026-12-29

- Rebuilt the gem around PostgreSQL `bytea` instead of `bit(n)` columns.
- Registers bithex types for all adapters so PostgreSQL-family adapters such as
  PostGIS resolve them; columns must still be PostgreSQL `bytea`.
- Added PostgreSQL migration helpers `t.bithex` for arbitrary `bytes:` lengths
  and digest-named `t.bithex_md5`, `t.bithex_sha1`, `t.bithex_sha224`,
  `t.bithex_sha256`, `t.bithex_sha384`, and `t.bithex_sha512` that derive
  lengths from the digest name; each creates a `bytea` column and matching
  `octet_length` check constraint, and Rails column options such as `index:`
  pass through.
- Hex digest values stay lowercase strings in ActiveRecord while PostgreSQL
  stores raw bytes and binary bind parameters.
- Added `Bithex::Type.new(bytes:)` for arbitrary fixed-length digests.
- Registered `:bithex` and namespaced digest types (`:bithex_md5`,
  `:bithex_sha1`, `:bithex_sha224`, `:bithex_sha256`, `:bithex_sha384`,
  `:bithex_sha512`) with `ActiveRecord::Type`; models declare attributes with
  Rails' native `attribute :md5, :bithex_md5` and `attribute :custom, :bithex,
  bytes: N` API instead of a custom macro.
- Validates exact hex length and format on assignment, serialization, and
  deserialization; normalizes uppercase input; accepts raw binary digest
  values; supports `bytea_output` `hex` and `escape`, including raw binary
  result strings from ActiveRecord calculations.
- Rejects unexpected options on digest-named type lookups and non-string,
  non-binary input on cast and validation.
- Serializes values through `serialize` on every path, including in-place
  mutation before save, so invalid hex cannot bypass validation. Serialized
  values use a `Bithex::Type::Data` subclass of
  `ActiveModel::Type::Binary::Data` with consistent `eql?` and `hash`.
- Decodes both PostgreSQL bytea text output modes with PostgreSQL's
  `unescape_bytea` directly.
- Documented that Active Record fixtures bypass model attribute types and
  require raw binary fixture values.
- Requires Ruby 3.3+ and ActiveRecord/Rails 8.0+.
- Added GitHub Actions matrix for Ruby 3.3-4.1 and ActiveRecord 8.0/8.1 with
  PostgreSQL 19, plus local `bin/ci` and gem build smoke checks.
- Reworked README with usage, constraints, compatibility, and measured storage
  and unique-index savings.
