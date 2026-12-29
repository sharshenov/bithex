require_relative "../database_helper"
require "base64"
require "tmpdir"

class BithexTestRecord < ActiveRecord::Base
  self.table_name = BithexTestDatabase::RECORDS_TABLE

  alias_attribute :digest, :md5
  attribute :digest, :bithex_md5
  attribute :sha1, :bithex_sha1
  attribute :sha256, :bithex_sha256
  attribute :custom, :bithex, bytes: 48
end

class BithexMultiAttributeRecord < ActiveRecord::Base
  self.table_name = BithexTestDatabase::RECORDS_TABLE

  attribute :md5, :bithex_md5
  attribute :sha1, :bithex_sha1
  attribute :sha1_copy, :bithex_sha1
end

class BithexDirectAttributeRecord < ActiveRecord::Base
  self.table_name = BithexTestDatabase::RECORDS_TABLE

  attribute :md5, :bithex_md5
  attribute :sha1, Bithex::Type.new(bytes: 20)
end

class BithexAbstractDigestRecord < ActiveRecord::Base
  self.abstract_class = true

  attribute :md5, :bithex_md5
end

class BithexInheritedDigestRecord < BithexAbstractDigestRecord
  self.table_name = BithexTestDatabase::RECORDS_TABLE
end

class BithexRegisteredTypeRecord < ActiveRecord::Base
  self.table_name = BithexTestDatabase::RECORDS_TABLE

  attribute :md5, :bithex, bytes: 16
  attribute :sha1, :bithex_sha1
  attribute :sha1_copy, :bithex, bytes: 20
  attribute :sha256, :bithex_sha256
  attribute :custom, :bithex, bytes: 48
end

class BithexRegisteredDigestRecord < ActiveRecord::Base
  self.table_name = BithexTestDatabase::RECORDS_TABLE

  attribute :md5, :bithex_md5
  attribute :sha256, :bithex_sha256
end

class BithexActiveRecordTest < Minitest::Test
  MD5 = "d41d8cd98f00b204e9800998ecf8427e"
  MD5_ALT = "098f6bcd4621d373cade4e832627b4f6"
  MD5_BACKSLASH = "5c" * 16
  SHA1 = "a9993e364706816aba3e25717850c26c9cd0d89d"
  SHA256 = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

  def setup
    BithexTestDatabase.setup!
    BithexTestRecord.delete_all
    ActiveRecord::Base.connection.execute("RESET bytea_output")
  end

  def teardown
    ActiveRecord::Base.connection.execute("RESET bytea_output")
  end

  def test_bithex_registers_the_type_on_each_attribute_and_alias
    assert_instance_of Bithex::Type, BithexTestRecord.type_for_attribute("md5")
    assert_instance_of Bithex::Type, BithexTestRecord.type_for_attribute("digest")
    assert_instance_of Bithex::Type, BithexTestRecord.type_for_attribute("sha1")
    assert_instance_of Bithex::Type, BithexTestRecord.type_for_attribute("sha256")
    assert_equal 16, BithexTestRecord.type_for_attribute("md5").bytes
    assert_equal 20, BithexTestRecord.type_for_attribute("sha1").bytes
    assert_equal 32, BithexTestRecord.type_for_attribute("sha256").bytes
  end

  def test_registers_multiple_attributes_with_same_digest_type
    type = BithexMultiAttributeRecord.type_for_attribute("sha1")
    other = BithexMultiAttributeRecord.type_for_attribute("sha1_copy")

    assert_instance_of Bithex::Type, type
    assert_instance_of Bithex::Type, other
    assert_equal 20, other.bytes
    assert_equal type, other
  end

  def test_registers_multiple_columns_with_registered_type
    record = BithexMultiAttributeRecord.create!(
      md5: MD5,
      sha1: SHA1,
      sha1_copy: SHA1.upcase
    )
    reloaded = BithexMultiAttributeRecord.find(record.id)

    assert_equal SHA1, reloaded.sha1
    assert_equal SHA1, reloaded.sha1_copy
  end

  def test_type_declared_on_abstract_base_applies_to_subclass
    type = BithexInheritedDigestRecord.type_for_attribute("md5")
    assert_instance_of Bithex::Type, type
    assert_equal 16, type.bytes

    record = BithexInheritedDigestRecord.create!(md5: MD5.upcase)
    assert_equal MD5, BithexInheritedDigestRecord.find(record.id).md5
  end

  def test_direct_attribute_api_round_trips_hex
    record = BithexDirectAttributeRecord.create!(md5: MD5, sha1: SHA1.upcase)

    reloaded = BithexDirectAttributeRecord.find(record.id)

    assert_equal MD5, reloaded.md5
    assert_equal SHA1, reloaded.sha1
  end

  def test_round_trips_all_digest_lengths_and_normalizes_case
    record = BithexTestRecord.create!(
      md5: MD5.upcase,
      sha1: SHA1,
      sha256: SHA256.upcase
    )

    reloaded = BithexTestRecord.find(record.id)

    assert_equal MD5, reloaded.md5
    assert_equal MD5, reloaded.digest
    assert_equal SHA1, reloaded.sha1
    assert_equal SHA256, reloaded.sha256
  end

  def test_stores_raw_bytes_with_expected_octet_lengths
    record = BithexTestRecord.create!(
      md5: MD5,
      sha1: SHA1,
      sha256: SHA256
    )

    row = ActiveRecord::Base.connection.select_rows(<<~SQL).first
      SELECT
        octet_length(md5),
        md5 = decode('#{MD5}', 'hex'),
        octet_length(sha1),
        sha1 = decode('#{SHA1}', 'hex'),
        octet_length(sha256),
        sha256 = decode('#{SHA256}', 'hex')
      FROM #{BithexTestDatabase::RECORDS_TABLE}
      WHERE id = #{record.id}
    SQL

    assert_equal [16, true, 20, true, 32, true], row
  end

  def test_finds_records_by_hex_digest_including_uppercase_input
    record = BithexTestRecord.create!(md5: MD5)

    assert_equal record, BithexTestRecord.find_by(md5: MD5)
    assert_equal record, BithexTestRecord.find_by(md5: MD5.upcase)
    assert_equal [record.id], BithexTestRecord.where(md5: MD5).pluck(:id)
    assert_equal [MD5], BithexTestRecord.where(md5: MD5).pluck(:md5)
  end

  def test_finds_records_by_digest_list
    first = BithexTestRecord.create!(md5: MD5)
    second = BithexTestRecord.create!(md5: MD5_ALT)

    found = BithexTestRecord.where(md5: [MD5, MD5_ALT.upcase]).order(:id).pluck(:id)

    assert_equal [first.id, second.id], found
  end

  def test_insert_all_uses_the_hex_bytea_type_and_unique_index
    attributes = {md5: MD5.upcase, sha1: SHA1, sha256: SHA256}

    2.times { BithexTestRecord.insert_all([attributes], unique_by: :md5) }

    assert_equal 1, BithexTestRecord.count
    assert_equal MD5, BithexTestRecord.first.md5
  end

  def test_updates_and_dirty_tracking
    record = BithexTestRecord.create!(md5: MD5)

    record.md5 = MD5_ALT.upcase

    assert record.changed?
    assert_equal MD5_ALT, record.md5

    record.save!
    record.reload

    assert_equal MD5_ALT, record.md5
  end

  def test_changed_in_place_detects_mutated_hex_string
    record = BithexTestRecord.create!(md5: MD5)
    reloaded = BithexTestRecord.find(record.id)
    expected = "0#{MD5[1..]}"

    reloaded.md5[0] = "0"

    assert reloaded.changed?

    reloaded.save!

    assert_equal expected, BithexTestRecord.find(record.id).md5
  end

  def test_rejects_invalid_hex_mutated_in_place_before_save
    record = BithexTestRecord.new(md5: MD5)
    record.md5[0] = "z"

    assert_raises(ArgumentError) { record.save! }
    assert_equal 0, BithexTestRecord.count
  end

  def test_rejects_invalid_values_on_assignment_and_query
    assert_raises(ArgumentError) do
      BithexTestRecord.new(md5: "z" * 32)
    end
    assert_raises(ArgumentError) do
      BithexTestRecord.new(md5: "abc")
    end
    assert_raises(ArgumentError) do
      BithexTestRecord.where(md5: "abc").to_a
    end
    assert_raises(ArgumentError) do
      BithexTestRecord.new(md5: 12345678901234567890123456789012)
    end
  end

  def test_nullable_digest_can_be_nil
    record = BithexTestRecord.create!(md5: MD5, sha1: nil, sha256: nil)

    reloaded = BithexTestRecord.find(record.id)

    assert_nil reloaded.sha1
    assert_nil reloaded.sha256
  end

  def test_binary_fixtures_load_into_bithex_columns
    raw = [MD5].pack("H*")

    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "bithex_fixtures.yml"), <<~YAML)
        one:
          md5: !!binary #{Base64.strict_encode64(raw)}
      YAML

      ActiveRecord::FixtureSet.reset_cache
      ActiveRecord::FixtureSet.create_fixtures(
        [dir],
        "bithex_fixtures",
        {"bithex_fixtures" => BithexTestRecord}
      )

      assert_equal MD5, BithexTestRecord.first.md5
    end
  ensure
    ActiveRecord::FixtureSet.reset_cache
  end

  def test_hex_fixture_values_are_not_converted_by_bithex_type
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "bithex_fixtures.yml"), <<~YAML)
        one:
          md5: #{MD5}
      YAML

      ActiveRecord::FixtureSet.reset_cache
      assert_raises(ActiveRecord::StatementInvalid) do
        ActiveRecord::FixtureSet.create_fixtures(
          [dir],
          "bithex_fixtures",
          {"bithex_fixtures" => BithexTestRecord}
        )
      end
    end
  ensure
    ActiveRecord::FixtureSet.reset_cache
  end

  def test_deserializes_hex_bytea_output
    record = BithexTestRecord.create!(md5: MD5, sha1: SHA1)

    ActiveRecord::Base.connection.execute("SET bytea_output = 'hex'")

    assert_equal MD5, BithexTestRecord.find(record.id).md5
    assert_equal SHA1, BithexTestRecord.find(record.id).sha1
    assert_equal [MD5], BithexTestRecord.where(id: record.id).pluck(:md5)
  end

  def test_supports_arbitrary_digest_length
    custom = "ab" * 48
    record = BithexTestRecord.create!(md5: MD5, custom: custom.upcase)

    assert_equal 48, BithexTestRecord.type_for_attribute("custom").bytes
    assert_equal custom, BithexTestRecord.find(record.id).custom
  end

  def test_accepts_raw_binary_digest_on_assignment_and_query
    raw = [MD5].pack("H*")
    record = BithexTestRecord.create!(md5: raw)

    assert_equal MD5, BithexTestRecord.find(record.id).md5
    assert_equal record, BithexTestRecord.find_by(md5: raw)
  end

  def test_digest_types_are_namespaced_and_do_not_conflict_with_app_types
    ActiveRecord::Type.register(:md5, ActiveModel::Type::String, adapter: :postgresql)

    assert_instance_of ActiveModel::Type::String, ActiveRecord::Type.lookup(:md5, adapter: :postgresql)
    assert_instance_of Bithex::Type, ActiveRecord::Type.lookup(:bithex_md5, adapter: :postgresql)
    assert_equal :bithex, BithexRegisteredDigestRecord.type_for_attribute("md5").type
  end

  def test_types_resolve_for_postgresql_family_adapters
    assert_instance_of Bithex::Type, ActiveRecord::Type.lookup(:bithex_md5, adapter: :postgis)

    custom = ActiveRecord::Type.lookup(:bithex, adapter: :postgis, bytes: 48)
    assert_instance_of Bithex::Type, custom
    assert_equal 48, custom.bytes
  end

  def test_digest_type_lookup_rejects_options
    error = assert_raises(ArgumentError) do
      ActiveRecord::Type.lookup(:bithex_md5, adapter: :postgresql, bytes: 32)
    end

    assert_includes error.message, "Unexpected options"
    assert_includes error.message, "bytes"
  end

  def test_calculations_handle_raw_binary_results_in_both_output_modes
    BithexTestRecord.create!(md5: MD5_ALT)
    BithexTestRecord.create!(md5: MD5)

    ["hex", "escape"].each do |mode|
      ActiveRecord::Base.connection.execute("SET bytea_output = '#{mode}'")

      assert_equal MD5_ALT, BithexTestRecord.minimum(:md5)
      assert_equal MD5, BithexTestRecord.maximum(:md5)
      assert_equal [MD5], BithexTestRecord.group(:sha1).maximum(:md5).values
    end
  end

  def test_registered_type_and_virtual_digest_types
    assert_equal 16, BithexRegisteredDigestRecord.type_for_attribute("md5").bytes
    assert_equal 32, BithexRegisteredDigestRecord.type_for_attribute("sha256").bytes
    assert_instance_of Bithex::Type, BithexRegisteredDigestRecord.type_for_attribute("sha256")

    Bithex::DIGEST_BYTES.each do |digest, bytes|
      name = :"bithex_#{digest}"
      type = ActiveRecord::Type.lookup(name, adapter: :postgresql)
      assert_instance_of Bithex::Type, type
      assert_equal bytes, type.bytes
      assert_equal :bithex, type.type
    end

    registered = BithexRegisteredTypeRecord.type_for_attribute("sha1_copy")
    assert_instance_of Bithex::Type, registered
    assert_equal 20, registered.bytes

    custom = "cd" * 48
    record = BithexRegisteredTypeRecord.create!(
      md5: MD5.upcase,
      sha1: SHA1.upcase,
      sha1_copy: SHA1.upcase,
      sha256: SHA256.upcase,
      custom: custom.upcase
    )

    reloaded = BithexRegisteredTypeRecord.find(record.id)
    assert_equal MD5, reloaded.md5
    assert_equal SHA1, reloaded.sha1
    assert_equal SHA1, reloaded.sha1_copy
    assert_equal SHA256, reloaded.sha256
    assert_equal custom, reloaded.custom
  end

  def test_check_constraint_rejects_wrong_length_rows
    assert_raises(ActiveRecord::StatementInvalid) do
      ActiveRecord::Base.connection.execute(<<~SQL)
        INSERT INTO #{BithexTestDatabase::RECORDS_TABLE} (md5)
        VALUES (decode('abc', 'hex'))
      SQL
    end
  end

  def test_finds_and_updates_aliased_attribute
    record = BithexTestRecord.create!(digest: MD5.upcase)

    assert_equal record, BithexTestRecord.find_by(digest: MD5)
    assert_equal [MD5], BithexTestRecord.where(id: record.id).pluck(:digest)

    BithexTestRecord.where(id: record.id).update_all(digest: MD5_ALT.upcase)
    assert_equal MD5_ALT, BithexTestRecord.find(record.id).md5
  end

  def test_insert_all_returning_requires_deserialization_to_hex
    result = BithexTestRecord.insert_all(
      [{md5: MD5.upcase, sha1: SHA1}],
      returning: %w[md5 sha1]
    )
    raw_md5, raw_sha1 = result.rows.first

    refute_equal MD5, raw_md5
    assert_equal MD5, BithexTestRecord.type_for_attribute("md5").deserialize(raw_md5)
    assert_equal SHA1, BithexTestRecord.type_for_attribute("sha1").deserialize(raw_sha1)
  end

  def test_update_all_update_columns_and_upsert_all
    record = BithexTestRecord.create!(md5: MD5)

    BithexTestRecord.where(id: record.id).update_all(md5: MD5_ALT.upcase)
    assert_equal MD5_ALT, BithexTestRecord.find(record.id).md5

    assert BithexTestRecord.find(record.id).update_columns(md5: MD5)
    assert_equal MD5, BithexTestRecord.find(record.id).md5

    BithexTestRecord.upsert_all([{md5: MD5_ALT}], unique_by: :md5)
    assert BithexTestRecord.exists?(md5: MD5_ALT.upcase)
  end

  def test_find_by_sql_and_select_use_bithex_type
    record = BithexTestRecord.create!(md5: MD5.upcase)

    assert_equal MD5, BithexTestRecord.find_by_sql(
      "SELECT * FROM #{BithexTestDatabase::RECORDS_TABLE} WHERE id = #{record.id}"
    ).first.md5
    assert_equal MD5, BithexTestRecord.where(id: record.id).select(:md5).first.md5
  end

  def test_reset_column_information_reloads_bithex_type
    record = BithexTestRecord.create!(md5: MD5)
    BithexTestRecord.reset_column_information

    assert_instance_of Bithex::Type, BithexTestRecord.type_for_attribute("md5")
    assert_equal MD5, BithexTestRecord.find(record.id).md5
  end

  def test_deserializes_escape_bytea_output
    record = BithexTestRecord.create!(md5: MD5, sha1: SHA1)
    backslash = BithexTestRecord.create!(md5: MD5_BACKSLASH)

    ActiveRecord::Base.connection.execute("SET bytea_output = 'escape'")

    assert_equal MD5, BithexTestRecord.find(record.id).md5
    assert_equal SHA1, BithexTestRecord.find(record.id).sha1
    assert_equal MD5_BACKSLASH, BithexTestRecord.find(backslash.id).md5
    assert_equal [MD5], BithexTestRecord.where(id: record.id).pluck(:md5)
    assert_equal [MD5_BACKSLASH], BithexTestRecord.where(id: backslash.id).pluck(:md5)
  end
end
