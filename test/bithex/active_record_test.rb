require_relative "../database_helper"

class BithexTestRecord < ActiveRecord::Base
  self.table_name = "bithex_test_records"

  alias_attribute :digest, :md5
  bithex :digest, bytes: 16
  bithex :sha1, bytes: 20
  bithex :sha256, bytes: 32
end

class BithexMultiAttributeRecord < ActiveRecord::Base
  self.table_name = "bithex_test_records"

  bithex :sha1, :sha1_copy, bytes: 20
end

class BithexMissingColumnRecord < ActiveRecord::Base
  self.table_name = "bithex_test_records"

  bithex :missing_digest, bytes: 16
end

class BithexOverriddenSubtypeRecord < ActiveRecord::Base
  self.table_name = "bithex_test_records"

  attribute :md5, ActiveModel::Type::String.new
  bithex :md5, bytes: 16
end

class BithexBinarySubtypeWrongColumnRecord < ActiveRecord::Base
  self.table_name = "bithex_wrong_column_records"

  attribute :md5, ActiveModel::Type::Binary.new
  bithex :md5, bytes: 16
end

class BithexDirectAttributeRecord < ActiveRecord::Base
  self.table_name = "bithex_test_records"

  bithex :md5, bytes: 16
  attribute :sha1, Bithex::Type.new(bytes: 20)
end

class BithexWrongColumnRecord < ActiveRecord::Base
  self.table_name = "bithex_wrong_column_records"

  bithex :md5, bytes: 16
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

  def test_bithex_registers_multiple_names_with_one_type
    type = BithexMultiAttributeRecord.type_for_attribute("sha1")
    other = BithexMultiAttributeRecord.type_for_attribute("sha1_copy")

    assert_instance_of Bithex::Type, type
    assert_instance_of Bithex::Type, other
    assert_equal 20, other.bytes
    assert_same type, other
  end

  def test_bithex_registers_multiple_columns_with_one_type
    record = BithexMultiAttributeRecord.create!(
      md5: MD5,
      sha1: SHA1,
      sha1_copy: SHA1.upcase
    )
    reloaded = BithexMultiAttributeRecord.find(record.id)

    assert_equal SHA1, reloaded.sha1
    assert_equal SHA1, reloaded.sha1_copy
  end

  def test_bithex_requires_at_least_one_attribute_name
    assert_raises(ArgumentError) { BithexTestRecord.bithex(bytes: 16) }
  end

  def test_bithex_rejects_non_bytea_column
    error = assert_raises(ActiveRecord::SerializationTypeMismatch) do
      BithexWrongColumnRecord.type_for_attribute("md5")
    end

    assert_includes error.message, "bytea"
  end

  def test_bithex_rejects_attribute_without_column
    assert_raises(ActiveRecord::SerializationTypeMismatch) do
      BithexMissingColumnRecord.type_for_attribute("missing_digest")
    end
  end

  def test_bithex_checks_column_type_instead_of_decorated_subtype
    assert_instance_of Bithex::Type,
      BithexOverriddenSubtypeRecord.type_for_attribute("md5")

    assert_raises(ActiveRecord::SerializationTypeMismatch) do
      BithexBinarySubtypeWrongColumnRecord.type_for_attribute("md5")
    end

    record = BithexOverriddenSubtypeRecord.create!(md5: MD5)
    assert_equal MD5, BithexOverriddenSubtypeRecord.find(record.id).md5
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
      FROM bithex_test_records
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
  end

  def test_nullable_digest_can_be_nil
    record = BithexTestRecord.create!(md5: MD5, sha1: nil, sha256: nil)

    reloaded = BithexTestRecord.find(record.id)

    assert_nil reloaded.sha1
    assert_nil reloaded.sha256
  end

  def test_deserializes_hex_bytea_output
    record = BithexTestRecord.create!(md5: MD5, sha1: SHA1)

    ActiveRecord::Base.connection.execute("SET bytea_output = 'hex'")

    assert_equal MD5, BithexTestRecord.find(record.id).md5
    assert_equal SHA1, BithexTestRecord.find(record.id).sha1
    assert_equal [MD5], BithexTestRecord.where(id: record.id).pluck(:md5)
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
