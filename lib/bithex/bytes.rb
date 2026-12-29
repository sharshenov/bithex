module Bithex
  def self.validate_bytes!(bytes)
    unless bytes.is_a?(Integer) && bytes.positive?
      raise ArgumentError, "bytes must be a positive Integer"
    end

    bytes
  end
end
