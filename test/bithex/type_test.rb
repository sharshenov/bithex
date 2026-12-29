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

  def test_cast_rejects_invalid_format_and_length
    assert_raises(ArgumentError) { @md5_type.cast("z" * 32) }
    assert_raises(ArgumentError) { @md5_type.cast("a" * 31) }
    assert_raises(ArgumentError) { @md5_type.cast("a" * 33) }
  end

  def test_assert_valid_value_allows_nil_uppercase_and_data
    @md5_type.assert_valid_value(nil)
    @md5_type.assert_valid_value(MD5.upcase)
    @md5_type.assert_valid_value(
      ActiveModel::Type::Binary::Data.new([MD5].pack("H*"))
    )
  end

  def test_assert_valid_value_rejects_invalid_values
    assert_raises(ArgumentError) { @md5_type.assert_valid_value("z" * 32) }
    assert_raises(ArgumentError) { @md5_type.assert_valid_value("abc") }
    assert_raises(ArgumentError) do
      @md5_type.assert_valid_value(
        ActiveModel::Type::Binary::Data.new("abc")
      )
    end
  end

  def test_serialize_returns_fixed_length_binary_data
    data = @md5_type.serialize(MD5.upcase)

    assert_instance_of ActiveModel::Type::Binary::Data, data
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

  def test_deserialize_hex_bytea_text
    assert_equal MD5, @md5_type.deserialize("\\x#{MD5}")
    assert_equal MD5, @md5_type.deserialize("\\x#{MD5.upcase}")
  end

  def test_deserialize_raw_binary_data
    data = ActiveModel::Type::Binary::Data.new([MD5].pack("H*"))

    assert_equal MD5, @md5_type.deserialize(data)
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

  def test_equal_types_with_same_byte_length
    other = Bithex::Type.new(bytes: 16)
    different = Bithex::Type.new(bytes: 20)

    assert_equal @md5_type, other
    assert_equal @md5_type.hash, other.hash
    refute_equal @md5_type, different
  end
end
