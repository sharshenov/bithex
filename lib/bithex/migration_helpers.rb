require "active_support/lazy_load_hooks"
require "pg"
require "bithex/bytes"
require "bithex/digest_bytes"

module Bithex
  module MigrationHelpers
    module ColumnMethods
      def bithex(*names, bytes:, **options)
        raise ArgumentError, "Missing column name(s) for bithex" if names.empty?

        bytes = Bithex.validate_bytes!(bytes)
        names.each do |name|
          column(name, :binary, **options)
          quoted_name = PG::Connection.quote_ident(name.to_s)
          check_constraint("octet_length(#{quoted_name}) = #{bytes}")
        end
      end

      Bithex::DIGEST_BYTES.each do |digest, bytes|
        define_method(:"bithex_#{digest}") do |*names, **options|
          if options.key?(:bytes)
            raise ArgumentError, "Unexpected bytes option for bithex_#{digest}"
          end

          bithex(*names, bytes: bytes, **options)
        end
      end
    end
  end
end

ActiveSupport.on_load(:active_record_postgresqladapter) do
  ActiveRecord::ConnectionAdapters::PostgreSQL::TableDefinition.include Bithex::MigrationHelpers::ColumnMethods
  ActiveRecord::ConnectionAdapters::PostgreSQL::Table.include Bithex::MigrationHelpers::ColumnMethods
end
