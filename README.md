# bithex

[![Gem Version](https://badge.fury.io/rb/bithex.svg)](https://rubygems.org/gems/bithex)

Store fixed-length hex digests as raw bytes in PostgreSQL `bytea` columns while
keeping lowercase hex strings as ActiveRecord attribute values.

`bithex` converts between the hex form used by Ruby (`Digest::MD5.hexdigest`,
`Digest::SHA1.hexdigest`, and friends) and the compact binary form stored in
PostgreSQL. The conversion happens only at the ActiveRecord boundary: model
values, queries, validations, and `insert_all` continue to use hex strings,
while PostgreSQL stores and indexes raw digest bytes. Any PostgreSQL-family
adapter, including PostGIS, resolves the bithex types; the database must be
PostgreSQL with `bytea` columns.

## Installation

Add `bithex` to the application Gemfile:

```ruby
gem "bithex", "~> 0.2"
```

## Usage

The column does not enforce a length in PostgreSQL, so pair the type with a
check constraint when the digest length is fixed. The PostgreSQL migration helpers
add a `bytea` column and that constraint in one call:

```ruby
class CreateUploads < ActiveRecord::Migration[8.1]
  def change
    create_table :uploads do |t|
      t.bithex_md5 :md5, null: false, index: { unique: true }
      t.bithex_sha1 :sha1
      t.bithex :custom_digest, bytes: 48, null: false
    end
  end
end
```

`t.bithex` adds a `bytea` column and a `CHECK (octet_length(column) = bytes)`
constraint for an arbitrary digest length. The digest-named helpers
`t.bithex_md5`, `t.bithex_sha1`, `t.bithex_sha224`, `t.bithex_sha256`,
`t.bithex_sha384`, and `t.bithex_sha512` derive `bytes` from the digest name so
migrations match the registered model attribute types; the column name is
independent, for example `t.bithex_sha1 :digest`. Rails column options pass through
for all helpers, including `null:`, `default:` (use a Proc returning a SQL
expression for bytea defaults), and Rails' native `index:` option. The helpers work
inside `create_table` and `change_table`.

The standard Rails operations remain available for existing tables or custom
migrations:

```ruby
class CreateUploads < ActiveRecord::Migration[8.1]
  def change
    create_table :uploads do |t|
      t.binary :md5, null: false
      t.binary :sha1
    end

    add_index :uploads, :md5, unique: true
    add_check_constraint :uploads, "octet_length(md5) = 16",
      name: "uploads_md5_length"
  end
end
```

`t.binary` maps to PostgreSQL `bytea`.

Declare the attributes on the model with Rails' `attribute` API:

```ruby
class Upload < ApplicationRecord
  attribute :md5, :bithex_md5
  attribute :sha1, :bithex_sha1
  attribute :sha256, :bithex_sha256
end
```

Common digest names are registered as namespaced Rails type symbols:
`:bithex_md5` (16 bytes), `:bithex_sha1` (20), `:bithex_sha224` (28),
`:bithex_sha256` (32), `:bithex_sha384` (48), and `:bithex_sha512` (64).
These names describe the digest length and hex format; they do not compute a
hash.

For arbitrary digest lengths use the registered `:bithex` type with `bytes`:

```ruby
class Upload < ApplicationRecord
  attribute :custom_digest, :bithex, bytes: 48
  attribute :thumbnail_digest, :bithex, bytes: 48
end
```

A digest column does not need a name matching its algorithm; use the type that
matches the stored digest:

```ruby
attribute :digest, :bithex_sha256
```

`bytes` is any positive integer. A type object can also be passed directly:

```ruby
class Upload < ApplicationRecord
  attribute :sha512, Bithex::Type.new(bytes: 64)
end
```

Hex validation and lowercase normalization are handled by `Bithex::Type` at
every boundary. Declare `alias_attribute` before the bithex attribute that
targets the alias, because Rails resolves aliases when the attribute is
declared.

### Reading and writing

```ruby
upload = Upload.create!(
  md5: Digest::MD5.hexdigest("payload"),
  sha1: Digest::SHA1.hexdigest("payload")
)

upload.md5
# => "d41d8cd98f00b204e9800998ecf8427e"

Upload.find_by(md5: upload.md5)
Upload.find_by(md5: upload.md5.upcase)
Upload.where(md5: digest_list).pluck(:md5)
Upload.insert_all(rows, unique_by: :md5)
```

- Model values are always lowercase hex strings.
- Uppercase hex input is accepted and normalized to lowercase.
- Raw binary digest bytes, such as `Digest::MD5.digest` or `Binary::Data`,
  are accepted and converted to lowercase hex.
- Assigning a value with the wrong length or non-hex characters raises
  `ArgumentError`. Non-string, non-binary values raise `ArgumentError`; blank
  strings are invalid hex and are not treated as `nil`.
- `nil` passes through when the column is nullable.
- Queries, `insert_all`, and `upsert_all` serialize digest values to binary
  bind parameters.
- Both PostgreSQL `bytea_output` modes (`hex` and `escape`) deserialize to the
  same hex string, including raw binary strings passed back by ActiveRecord
  calculations such as `minimum` and `maximum`. Text output is decoded with
  PostgreSQL's `unescape_bytea`; raw binary strings are converted directly.

The type validates the hex format in Ruby. `t.bithex` adds the
`octet_length` check constraint automatically; for standard migrations add it
as shown above to keep the fixed-length invariant in PostgreSQL as well.

Raw SQL fragments with placeholders bypass the model attribute type:
`where("md5 = ?", hex_digest)` compares against ASCII hex bytes and will not
match stored digests. Use `decode(?, 'hex')` or `Binary::Data` when binding
values in raw SQL, or bind through `where(md5: ...)` so the attribute type
serializes the value.

### Fixtures

Active Record fixtures load through the schema column type, not the model
attribute type. Fixture values for bithex columns must be raw binary bytes,
not hex strings:

```yaml
one:
  md5: !!binary <base64 of the raw 16-byte digest>
```

A hex string fixture is stored as ASCII hex bytes; it will fail an
`octet_length` check constraint or silently write the wrong digest. Use binary
fixture values, `insert_all`, or factory-created records instead.

### Returning values

`insert_all` and `upsert_all` with `returning:` return raw PostgreSQL `bytea`
text from ActiveRecord rather than model-cast hex strings. Deserialize those
values with the attribute type or reload the records before comparing them to
hex digests.

## Why bytea

Hex strings store two characters per digest byte: an MD5 digest is 32
characters as `varchar(32)`, while `bytea` stores it in 16 raw bytes. The same
2x payload saving applies to other digest lengths, though PostgreSQL tuple and
index overhead make the whole-table saving smaller.

`bit(n)` is not a better alternative: bit strings serialize to long `0`/`1`
text and convert more expensively than hex. `uuid` is fixed at 16 bytes and
fits MD5 only, while `bytea` works for every digest length.

## Development

Run the test suite against a PostgreSQL database. `BITHEX_DATABASE_URL`
overrides the connection URL configured in `test/database_helper.rb`:

```bash
bundle install
bundle exec rake test
```

`bin/ci` is the local verification gate: it runs the Ruby and ActiveRecord test
matrix and the gem build smoke check.

## License

The gem is available as open source under the terms of the MIT License.
