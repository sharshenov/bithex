require "bithex/type"

module Bithex
  module ActiveRecordExtension
    def self.included(model)
      model.extend(ClassMethods)
    end

    module ClassMethods
      def bithex(*names, bytes:)
        if names.empty?
          raise ArgumentError, "bithex requires at least one attribute name"
        end

        type = Bithex::Type.new(bytes: bytes)

        decorate_attributes(names) do |name, _subtype|
          column = columns_hash[name]
          unless column&.sql_type == "bytea"
            raise ActiveRecord::SerializationTypeMismatch,
              "Expected '#{name}' to be a bytea column. Check DB column type."
          end

          type
        end
      end
    end
  end
end
