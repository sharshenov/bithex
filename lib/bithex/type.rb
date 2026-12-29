require "active_record"
require "pg"
require "bithex/bytes"

module Bithex
  # Stores a fixed-length digest as raw bytes in a PostgreSQL bytea column
  # while exposing the value as a lowercase hex string in Ruby.
  #
  # PostgreSQL bytea text output is decoded with
  # PG::Connection.unescape_bytea. Raw byte values arrive as
  # ActiveModel::Type::Binary::Data or binary strings from ActiveRecord
  # calculations.
  class Type < ActiveRecord::Type::Binary
    HEX_FORMAT = /\A[0-9a-fA-F]+\z/
    private_constant :HEX_FORMAT

    # Rails' Binary::Data lacks eql?/hash, which makes QueryAttribute hashes
    # inconsistent for equal bind values.
    class Data < ActiveModel::Type::Binary::Data
      def eql?(other)
        other.is_a?(self.class) && to_s == other.to_s
      end

      def hash
        [self.class, to_s].hash
      end
    end

    def initialize(bytes:)
      super(limit: Bithex.validate_bytes!(bytes))
    end

    def type
      :bithex
    end

    def bytes
      limit
    end

    def hex_length
      bytes * 2
    end

    def cast(value)
      return if value.nil?

      raw = binary_bytes(value)
      if raw && (value.is_a?(ActiveModel::Type::Binary::Data) || raw.bytesize == bytes)
        return bytes_to_hex(raw)
      end

      unless value.is_a?(String)
        raise ArgumentError,
          "Expected #{value.inspect} to be a #{hex_length}-character hexadecimal String or #{bytes}-byte binary digest"
      end

      normalize_hex(value)
    end

    def serialize(value)
      return if value.nil?

      encode_hex(cast(value))
    end

    def deserialize(value)
      return if value.nil?

      raw = binary_bytes(value)
      return bytes_to_hex(raw) if raw

      text = value.to_s
      if text.start_with?("\\x")
        return normalize_hex(text.byteslice(2, text.bytesize - 2))
      end

      bytes_to_hex(PG::Connection.unescape_bytea(text))
    end

    # Validation and casting share the accepted input domain.
    def assert_valid_value(value)
      cast(value)
      nil
    end

    private

    def binary_bytes(value)
      if value.is_a?(ActiveModel::Type::Binary::Data)
        value.to_s
      elsif value.is_a?(String) && value.encoding == Encoding::BINARY
        value
      end
    end

    def normalize_hex(value)
      validate_hex!(value)
      value.downcase.force_encoding(Encoding::UTF_8)
    end

    def bytes_to_hex(value)
      validate_bytes!(value)
      value.unpack1("H*").force_encoding(Encoding::UTF_8)
    end

    def encode_hex(value)
      Data.new([value].pack("H*"))
    end

    def validate_hex!(value)
      valid = value.encoding.ascii_compatible? && value.valid_encoding? &&
        value.bytesize == hex_length && HEX_FORMAT.match?(value)
      return if valid

      raise ArgumentError,
        "Expected #{value.inspect} to be #{hex_length} hexadecimal characters (#{bytes} bytes)"
    end

    def validate_bytes!(value)
      return if value.bytesize == bytes

      raise ArgumentError,
        "Expected #{bytes} bytes, got #{value.bytesize} bytes"
    end
  end
end
