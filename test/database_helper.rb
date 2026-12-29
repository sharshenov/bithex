require_relative "test_helper"

module BithexTestDatabase
  DATABASE_URL = ENV.fetch(
    "BITHEX_DATABASE_URL",
    "postgresql://postgres:postgres@127.0.0.1:5432/bithex_test"
  )
  SCHEMA_NAME = "bithex_test_#{Process.pid}"
  RECORDS_TABLE = "#{SCHEMA_NAME}.bithex_test_records"

  def self.setup!
    return if @setup_done

    ActiveRecord::Base.connection_pool.with_connection do |connection|
      schema = connection.quote_column_name(SCHEMA_NAME)
      records_table = connection.quote_table_name(RECORDS_TABLE)

      connection.execute("DROP SCHEMA IF EXISTS #{schema} CASCADE")
      connection.execute("CREATE SCHEMA #{schema}")
      connection.schema_cache.clear!

      connection.execute(<<~SQL)
        CREATE TABLE #{records_table} (
          id bigserial PRIMARY KEY,
          md5 bytea NOT NULL,
          sha1 bytea,
          sha1_copy bytea,
          sha256 bytea,
          custom bytea,
          CONSTRAINT bithex_test_records_md5_length CHECK (octet_length(md5) = 16),
          CONSTRAINT bithex_test_records_sha1_length CHECK (octet_length(sha1) = 20),
          CONSTRAINT bithex_test_records_sha1_copy_length CHECK (octet_length(sha1_copy) = 20),
          CONSTRAINT bithex_test_records_sha256_length CHECK (octet_length(sha256) = 32),
          CONSTRAINT bithex_test_records_custom_length CHECK (octet_length(custom) = 48)
        )
      SQL
      connection.execute(
        "CREATE UNIQUE INDEX bithex_test_records_md5_idx ON #{records_table} (md5)"
      )
    end

    Minitest.after_run { teardown! }
    @setup_done = true
  end

  def self.teardown!
    return unless @setup_done

    ActiveRecord::Base.connection_pool.with_connection do |connection|
      schema = connection.quote_column_name(SCHEMA_NAME)
      connection.execute("DROP SCHEMA IF EXISTS #{schema} CASCADE")
    end
    @setup_done = false
  end
end

ActiveRecord::Base.establish_connection(BithexTestDatabase::DATABASE_URL)
