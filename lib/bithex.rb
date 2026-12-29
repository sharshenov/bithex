require "active_record"

require "bithex/version"
require "bithex/type"
require "bithex/active_record_extension"

ActiveRecord::Base.include Bithex::ActiveRecordExtension
