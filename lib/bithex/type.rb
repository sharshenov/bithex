require "active_record"
require "pg"
require "active_record/connection_adapters/postgresql/oid/bytea"

module Bithex
  # Stores a fixed-length digest as raw bytes in a PostgreSQL bytea column
  # while exposing the value as a lowercase hex string in Ruby.
  #
  # Bytea text decoding (hex and escape output) is delegated to ActiveRecord's
  # PostgreSQL bytea type; raw byte values arrive as
  # ActiveModel::Type::Binary::Data.
  class Type < ActiveRecord::Type::Binary
    BYTEA = ActiveRecord::ConnectionAdapters::PostgreSQL::OID::Bytea.new
    HEX_FORMAT = /\A[0-9a-f]+\z/
    private_constant :BYTEA, :HEX_FORMAT

    attr_reader :bytes

    def initialize(bytes:)
      unless bytes.is_a?(Integer) && bytes.positive?
        raise ArgumentError, "bytes must be a positive Integer"
      end

      @bytes = bytes
      super()
    end

    def type
      :bithex
    end

    def hex_length
      bytes * 2
    end

    def cast(value)
      return if value.nil?
      return deserialize(value) if value.is_a?(ActiveModel::Type::Binary::Data)

      hex = value.to_s.downcase
      validate_hex!(hex)
      hex.encode(Encoding::UTF_8)
    end

    def serialize(value)
      return if value.nil?

      hex = cast(value)
      ActiveModel::Type::Binary::Data.new([hex].pack("H*"))
    end

    def deserialize(value)
      raw = BYTEA.deserialize(value)
      return if raw.nil?

      validate_bytes!(raw)
      raw.unpack1("H*").encode(Encoding::UTF_8)
    end

    alias assert_valid_value cast

    def ==(other)
      self.class == other.class && bytes == other.bytes
    end
    alias eql? ==

    def hash
      [self.class, bytes].hash
    end

    private

    def validate_hex!(value)
      return if value.bytesize == hex_length && HEX_FORMAT.match?(value)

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
