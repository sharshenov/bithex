require_relative "../database_helper"

class BithexMigrationHelpersTest < Minitest::Test
  def setup
    BithexTestDatabase.setup!
    @connection = ActiveRecord::Base.connection
  end

  def test_bithex_helper_creates_bytea_columns_check_constraints_and_index
    table = table_name("digests")

    @connection.create_table(table) do |t|
      t.bithex :md5, bytes: 16, null: false, index: { unique: true }
      t.bithex :sha1, bytes: 20
      t.bithex :custom, bytes: 48, null: false
    end

    columns = columns_for(table)
    assert_equal "bytea", columns.fetch("md5").sql_type
    refute columns.fetch("md5").null
    assert_equal "bytea", columns.fetch("sha1").sql_type
    assert columns.fetch("sha1").null
    assert_equal "bytea", columns.fetch("custom").sql_type
    refute columns.fetch("custom").null

    constraints = @connection.check_constraints(table).map(&:expression)
    assert_includes constraints, "octet_length(md5) = 16"
    assert_includes constraints, "octet_length(sha1) = 20"
    assert_includes constraints, "octet_length(custom) = 48"

    index = @connection.indexes(table).find { |candidate| candidate.columns == ["md5"] }
    assert index&.unique

    assert_raises(ActiveRecord::StatementInvalid) do
      @connection.execute(
        "INSERT INTO #{@connection.quote_table_name(table)} (md5) VALUES (decode('abc', 'hex'))"
      )
    end
  ensure
    drop_table(table)
  end

  def test_bithex_helper_accepts_multiple_names_and_native_index_option
    table = table_name("custom")

    @connection.create_table(table) do |t|
      t.bithex :first, :second, bytes: 32, null: false, index: { unique: true }
    end

    columns = columns_for(table)
    assert_equal "bytea", columns.fetch("first").sql_type
    assert_equal "bytea", columns.fetch("second").sql_type
    refute columns.fetch("first").null
    refute columns.fetch("second").null

    constraints = @connection.check_constraints(table).map(&:expression)
    assert_includes constraints, "octet_length(first) = 32"
    assert_includes constraints, "octet_length(second) = 32"

    indexes = @connection.indexes(table)
    assert indexes.find { |index| index.columns == ["first"] }&.unique
    assert indexes.find { |index| index.columns == ["second"] }&.unique
  ensure
    drop_table(table)
  end

  def test_named_digest_helpers_create_bytea_columns_and_check_constraints
    table = table_name("named_digests")

    @connection.create_table(table) do |t|
      Bithex::DIGEST_BYTES.each_key do |digest|
        t.public_send(:"bithex_#{digest}", :"#{digest}_digest", null: false)
      end
      t.bithex :custom_digest, bytes: 48, null: false
    end

    columns = columns_for(table)
    constraints = @connection.check_constraints(table).map(&:expression)

    Bithex::DIGEST_BYTES.each do |digest, bytes|
      name = "#{digest}_digest"
      assert_equal "bytea", columns.fetch(name).sql_type
      refute columns.fetch(name).null
      assert_includes constraints, "octet_length(#{name}) = #{bytes}"
    end
    assert_equal "bytea", columns.fetch("custom_digest").sql_type
    assert_includes constraints, "octet_length(custom_digest) = 48"
  ensure
    drop_table(table)
  end

  def test_bithex_helper_rejects_non_positive_bytes
    table = table_name("invalid_bytes")

    error = assert_raises(ArgumentError) do
      @connection.create_table(table) do |t|
        t.bithex :md5, bytes: 0
      end
    end

    assert_equal "bytes must be a positive Integer", error.message
    refute @connection.table_exists?(table)
  ensure
    drop_table(table)
  end

  def test_named_digest_helpers_reject_explicit_bytes
    table = table_name("named_bytes")

    error = assert_raises(ArgumentError) do
      @connection.create_table(table) do |t|
        t.bithex_md5 :digest, bytes: 32
      end
    end

    assert_equal "Unexpected bytes option for bithex_md5", error.message
    refute @connection.table_exists?(table)
  ensure
    drop_table(table)
  end

  def test_bithex_helper_passes_through_rails_default_expression
    table = table_name("default")
    md5 = "d41d8cd98f00b204e9800998ecf8427e"

    @connection.create_table(table) do |t|
      t.bithex :md5, bytes: 16, default: -> { "decode('#{md5}', 'hex')" }
    end
    @connection.execute(
      "INSERT INTO #{@connection.quote_table_name(table)} DEFAULT VALUES"
    )

    stored = @connection.select_value(
      "SELECT encode(md5, 'hex') FROM #{@connection.quote_table_name(table)}"
    )
    assert_equal md5, stored
  ensure
    drop_table(table)
  end

  def test_change_table_adds_bithex_column_and_check_constraint
    table = table_name("alter")

    @connection.create_table(table) do |t|
      t.string :name
    end
    @connection.change_table(table) do |t|
      t.bithex :sha256, bytes: 32, null: false
    end

    columns = columns_for(table)
    assert_equal "bytea", columns.fetch("sha256").sql_type
    refute columns.fetch("sha256").null
    assert_includes @connection.check_constraints(table).map(&:expression),
      "octet_length(sha256) = 32"
  ensure
    drop_table(table)
  end

  private

  def table_name(suffix)
    "#{BithexTestDatabase::SCHEMA_NAME}.bithex_migration_#{suffix}"
  end

  def columns_for(table)
    @connection.columns(table).to_h { |column| [column.name, column] }
  end

  def drop_table(table)
    @connection.drop_table(table, if_exists: true) if table
  end
end
