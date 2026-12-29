require_relative "lib/bithex/version"

Gem::Specification.new do |spec|
  spec.name = "bithex"
  spec.version = Bithex::VERSION
  spec.authors = ["Rustam Sharshenov"]
  spec.email = ["rustam@sharshenov.com"]

  spec.summary = "Store hex digest strings as PostgreSQL bytea"
  spec.description = "Stores fixed-length hex digests as raw bytes in PostgreSQL bytea columns while exposing lowercase hex strings through ActiveRecord attributes."
  spec.homepage = "https://github.com/sharshenov/bithex"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3.0"

  spec.files = Dir[
    "lib/**/*",
    "README.md",
    "LICENSE.txt",
    "CHANGELOG.md"
  ].select { |path| File.file?(path) }.sort
  spec.require_paths = ["lib"]

  spec.metadata = {
    "source_code_uri" => "https://github.com/sharshenov/bithex",
    "changelog_uri" => "https://github.com/sharshenov/bithex/blob/master/CHANGELOG.md",
    "rubygems_mfa_required" => "true"
  }

  spec.add_dependency "activerecord", ">= 8.0", "< 9.0"
  spec.add_dependency "pg", ">= 1.4", "< 2"

  spec.add_development_dependency "minitest", ">= 5.0"
  spec.add_development_dependency "rake", ">= 13.0"
end
