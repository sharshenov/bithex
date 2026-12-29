require_relative "test_helper"

module BithexTestDatabase
  DATABASE_URL = ENV.fetch(
    "BITHEX_DATABASE_URL",
    "postgresql://postgres:postgres@127.0.0.1:5432/bithex_test"
  )
  SCHEMA_NAME = "bithex_test_#{Process.pid}"

  def self.setup!
    return if @setup_done

    ActiveRecord::Base.establish_connection(DATABASE_URL)

    ActiveRecord::Base.connection_pool.with_connection do |connection|
      schema = connection.quote_column_name(SCHEMA_NAME)

      connection.execute("DROP SCHEMA IF EXISTS #{schema} CASCADE")
      connection.execute("CREATE SCHEMA #{schema}")
      connection.execute("SET search_path TO #{schema}")
      connection.schema_cache.clear!

      connection.execute(<<~SQL)
        CREATE TABLE bithex_test_records (
          id bigserial PRIMARY KEY,
          md5 bytea NOT NULL,
          sha1 bytea,
          sha1_copy bytea,
          sha256 bytea
        )
      SQL
      connection.execute(
        "CREATE UNIQUE INDEX bithex_test_records_md5_idx ON bithex_test_records (md5)"
      )
      connection.execute(<<~SQL)
        CREATE TABLE bithex_wrong_column_records (
          id bigserial PRIMARY KEY,
          md5 text
        )
      SQL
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
