# bithex

[![Gem Version](https://badge.fury.io/rb/bithex.svg)](https://rubygems.org/gems/bithex)

Store fixed-length hex digests as raw bytes in PostgreSQL `bytea` columns while
keeping lowercase hex strings as ActiveRecord attribute values.

`bithex` converts between the hex form used by Ruby (`Digest::MD5.hexdigest`,
`Digest::SHA1.hexdigest`, and friends) and the compact binary form stored in
PostgreSQL. The conversion happens only at the ActiveRecord boundary: model
values, queries, validations, and `insert_all` continue to use hex strings,
while PostgreSQL stores and indexes raw digest bytes.

## Requirements and compatibility

See `bithex.gemspec` for the supported Ruby, ActiveRecord/Rails, and `pg`
version bounds. The database must be PostgreSQL with a `bytea` column.

## Installation

Add `bithex` to the application Gemfile:

```ruby
gem "bithex"
```

## Usage

Create a `bytea` column. The column does not enforce a length in PostgreSQL, so
pair the type with a check constraint when the digest length is fixed:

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

Declare the attributes on the model with their byte length:

```ruby
class Upload < ApplicationRecord
  bithex :md5, bytes: 16
  bithex :sha1, bytes: 20
  bithex :sha256, bytes: 32
end
```

`bytes` is the digest byte length: 16 for MD5, 20 for SHA-1, 32 for SHA-256.
Multiple attributes with the same length can be declared together:

```ruby
bithex :md5, :thumbnail_md5, bytes: 16
```

The low-level attribute API is available directly for columns already known
to be `bytea`. Unlike `bithex`, it does not validate the database column type
when the schema loads:

```ruby
class Upload < ApplicationRecord
  attribute :sha512, Bithex::Type.new(bytes: 64)
end
```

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
- Assigning a value with the wrong length or non-hex characters raises
  `ArgumentError`.
- Declaring a `bithex` attribute on a non-`bytea` column raises
  `ActiveRecord::SerializationTypeMismatch` when the model schema loads.
- `nil` passes through when the column is nullable.
- Queries and `insert_all` serialize hex values to binary bind parameters.
- Both PostgreSQL `bytea_output` modes (`hex` and `escape`) deserialize to the
  same hex string.
- The type delegates PostgreSQL bytea text decoding to ActiveRecord's bytea
  type; raw byte values use `ActiveModel::Type::Binary::Data` internally.

The type validates the hex format in Ruby. Add the `octet_length` check
constraint as shown above to keep the fixed-length invariant in PostgreSQL as
well.

## Why bytea, not bit strings or varchar

Hex strings waste space because every byte of digest is stored as two
characters. A 16-byte MD5 digest is 32 hex characters as `varchar(32)`, while
`bytea` stores the same digest in 16 raw bytes. SHA-1 is 40 characters versus 20
bytes. That is a 2x saving for the digest payload itself.

The saving on the whole table and index is smaller because PostgreSQL tuple and
B-tree overhead remain:

- On a media-like table with 11 columns and 1,000,000 rows, MD5 `bytea` saved
  about 14 percent heap space, 31 percent on the unique digest B-tree, and about
  20 percent for heap plus digest index combined.
- On a 1,000,000-row table with just an id and digest, SHA-1 `bytea` saved about
  22 percent heap space, 40 percent on the unique digest B-tree, and about 30
  percent combined.
- The unique B-tree index saving is not 2x.

Measurements use synthetic 1,000,000-row tables on PostgreSQL 18.2, with sizes
from `pg_size_pretty`. `media-like` has `id`, digest, `smallint`
dimensions/state, integer count, timestamp, bigint, and boolean columns.
`isolated` has only `id` and digest.

| Schema / column type | Avg tuple | Heap | Unique digest index |
|---|---:|---:|---:|
| media-like MD5, `varchar(32)` | 105 B | 112 MB | 56 MB |
| media-like MD5, `bytea` | 89 B | 97 MB | 39 MB |
| media-like MD5, `bit(128)` | 89 B | 97 MB | 39 MB |
| media-like MD5, `uuid` | 81 B | 89 MB | 30 MB |
| isolated SHA-1, `varchar(40)` | 69 B | 74 MB | 65 MB |
| isolated SHA-1, `bytea` | 49 B | 57 MB | 39 MB |
| isolated SHA-1, `bit(160)` | 53 B | 57 MB | 47 MB |

`bit(n)` is not a better hashing column: the SHA-1 `bit(160)` index was larger
than `bytea`, bit strings serialize to 128/160-character `0`/`1` text (4x the
hex length and 8x the raw byte length), and converting between hex and bit
strings costs more CPU. `uuid` is 16 bytes fixed and smaller for MD5-only
storage, but it misuses UUID semantics and does not generalize to SHA-1 or
SHA-256.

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
