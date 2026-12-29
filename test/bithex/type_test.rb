require_relative "../test_helper"

class BithexTypeTest < Minitest::Test
  MD5 = "d41d8cd98f00b204e9800998ecf8427e"
  SHA1 = "a9993e364706816aba3e25717850c26c9cd0d89d"

  def setup
    @md5_type = Bithex::Type.new(bytes: 16)
    @sha1_type = Bithex::Type.new(bytes: 20)
  end

  def test_requires_positive_integer_byte_length
    assert_raises(ArgumentError) { Bithex::Type.new(bytes: 0) }
    assert_raises(ArgumentError) { Bithex::Type.new(bytes: -16) }
    assert_raises(ArgumentError) { Bithex::Type.new(bytes: "16") }
    assert_raises(ArgumentError) { Bithex::Type.new }
  end

  def test_type_and_binary_flags
    assert_equal :bithex, @md5_type.type
    assert @md5_type.binary?
    assert_equal 32, @md5_type.hex_length
    assert_equal 40, @sha1_type.hex_length
  end

  def test_cast_normalizes_hex_to_lowercase
    assert_equal MD5, @md5_type.cast(MD5.upcase)
    assert_equal MD5, @md5_type.cast(MD5)
  end

  def test_cast_from_binary_data
    data = ActiveModel::Type::Binary::Data.new([MD5].pack("H*"))

    assert_equal MD5, @md5_type.cast(data)
  end

  def test_cast_from_raw_binary_string
    raw = [MD5].pack("H*")

    assert_equal MD5, @md5_type.cast(raw)
  end

  def test_cast_nil_passes_through
    assert_nil @md5_type.cast(nil)
  end

  def test_cast_and_deserialize_return_utf8_hex
    data = ActiveModel::Type::Binary::Data.new([MD5].pack("H*"))

    assert_equal Encoding::UTF_8, @md5_type.cast(MD5.upcase).encoding
    assert_equal Encoding::UTF_8, @md5_type.cast(data).encoding
    assert_equal Encoding::UTF_8, @md5_type.deserialize("\\x#{MD5}").encoding
    assert_equal Encoding::UTF_8, @md5_type.deserialize(data).encoding
  end

  def test_cast_from_binary_encoded_hex_string
    assert_equal MD5, @md5_type.cast(MD5.b)
  end

  def test_cast_rejects_invalid_format_and_length
    assert_raises(ArgumentError) { @md5_type.cast("z" * 32) }
    assert_raises(ArgumentError) { @md5_type.cast("a" * 31) }
    assert_raises(ArgumentError) { @md5_type.cast("a" * 33) }
    assert_raises(ArgumentError) { @md5_type.cast(("a" * 31 + "\xFF").force_encoding(Encoding::UTF_8)) }
    assert_raises(ArgumentError) { @md5_type.cast(12345678901234567890123456789012) }
  end

  def test_assert_valid_value_allows_nil_uppercase_data_and_raw_binary
    @md5_type.assert_valid_value(nil)
    @md5_type.assert_valid_value(MD5.upcase)
    @md5_type.assert_valid_value(
      ActiveModel::Type::Binary::Data.new([MD5].pack("H*"))
    )
    @md5_type.assert_valid_value([MD5].pack("H*"))
  end

  def test_assert_valid_value_rejects_invalid_values
    assert_raises(ArgumentError) { @md5_type.assert_valid_value("z" * 32) }
    assert_raises(ArgumentError) { @md5_type.assert_valid_value("abc") }
    assert_raises(ArgumentError) do
      @md5_type.assert_valid_value(
        ActiveModel::Type::Binary::Data.new("abc")
      )
    end
    assert_raises(ArgumentError) do
      @md5_type.assert_valid_value(12345678901234567890123456789012)
    end
  end

  def test_serialize_returns_fixed_length_binary_data
    data = @md5_type.serialize(MD5.upcase)

    assert_kind_of ActiveModel::Type::Binary::Data, data
    assert_instance_of Bithex::Type::Data, data
    assert_equal 16, data.to_s.bytesize
    assert_equal [MD5].pack("H*"), data.to_s
  end

  def test_serialize_nil_passes_through
    assert_nil @md5_type.serialize(nil)
  end

  def test_changed_in_place_handles_raw_binary_data
    raw = @md5_type.serialize(MD5)

    refute @md5_type.changed_in_place?(raw, MD5)
    assert @md5_type.changed_in_place?(raw, "0" * 32)
  end

  def test_serialize_rejects_invalid_hex
    assert_raises(ArgumentError) { @md5_type.serialize("abc") }
  end

  def test_serialized_data_has_consistent_equality_and_hash
    first = @md5_type.serialize(MD5.upcase)
    second = @md5_type.serialize(MD5.dup)

    assert_equal first, second
    assert first.eql?(second)
    assert_equal first.hash, second.hash
    refute first.eql?(ActiveModel::Type::Binary::Data.new([MD5].pack("H*")))

    first_query = ActiveRecord::Relation::QueryAttribute.new("md5", MD5, @md5_type)
    second_query = ActiveRecord::Relation::QueryAttribute.new("md5", MD5.dup, @md5_type)

    assert_equal first_query, second_query
    assert first_query.eql?(second_query)
    assert_equal first_query.hash, second_query.hash
  end

  def test_deserialize_hex_bytea_text
    assert_equal MD5, @md5_type.deserialize("\\x#{MD5}")
    assert_equal MD5, @md5_type.deserialize("\\x#{MD5.upcase}")
  end

  def test_deserialize_raw_binary_data
    data = ActiveModel::Type::Binary::Data.new([MD5].pack("H*"))

    assert_equal MD5, @md5_type.deserialize(data)
  end

  def test_deserialize_raw_binary_string
    assert_equal MD5, @md5_type.deserialize([MD5].pack("H*"))

    prefixed = "5c78" + "ab" * 14
    assert_equal prefixed, @md5_type.deserialize([prefixed].pack("H*"))
  end

  def test_deserialize_printable_escape_text_with_raw_byte_length
    assert_equal "61" * 16, @md5_type.deserialize("a" * 16)
  end

  def test_deserialize_nil_passes_through
    assert_nil @md5_type.deserialize(nil)
  end

  def test_deserialize_rejects_wrong_byte_length
    assert_raises(ArgumentError) do
      @md5_type.deserialize(ActiveModel::Type::Binary::Data.new("abc"))
    end
    assert_raises(ArgumentError) { @md5_type.deserialize("\\x#{SHA1}") }
  end

  def test_deserialize_rejects_invalid_hex_bytea_text
    assert_raises(ArgumentError) { @md5_type.deserialize("\\x" + "z" * 32) }
    assert_raises(ArgumentError) { @md5_type.deserialize("\\x" + "a" * 31) }
    assert_raises(ArgumentError) { @md5_type.deserialize("\\x" + "a" * 33) }
  end

  def test_deserialize_rejects_wrong_length_raw_binary_string
    ascii = ("a" * 20).b
    backslashes = ("\\" * 20).b

    assert_equal "Expected 16 bytes, got 20 bytes",
      assert_raises(ArgumentError) { @md5_type.deserialize(ascii) }.message
    assert_equal "Expected 16 bytes, got 20 bytes",
      assert_raises(ArgumentError) { @md5_type.deserialize(backslashes) }.message
  end

  def test_supports_arbitrary_byte_lengths
    type = Bithex::Type.new(bytes: 48)
    hex = "ab" * 48
    data = type.serialize(hex.upcase)

    assert_equal 48, type.bytes
    assert_equal 96, type.hex_length
    assert_equal hex, type.cast(hex.upcase)
    assert_equal hex, type.deserialize(data)
    assert_equal 48, data.to_s.bytesize
  end

  def test_equal_types_with_same_byte_length
    other = Bithex::Type.new(bytes: 16)
    different = Bithex::Type.new(bytes: 20)

    assert_equal @md5_type, other
    assert_equal @md5_type.hash, other.hash
    refute_equal @md5_type, different
    assert_equal :bithex, other.type
  end
end
