require "active_record"

require "bithex/version"
require "bithex/digest_bytes"
require "bithex/type"

ActiveRecord::Type.register(:bithex, Bithex::Type)

Bithex::DIGEST_BYTES.each do |digest, bytes|
  name = :"bithex_#{digest}"
  ActiveRecord::Type.register(name) do |_, *args, **options|
    unless args.empty? && options.empty?
      details = [args, options].reject(&:empty?).map(&:inspect).join(", ")
      raise ArgumentError, "Unexpected options for #{name.inspect}: #{details}"
    end

    Bithex::Type.new(bytes: bytes)
  end
end

require "bithex/migration_helpers"
