require "open3"
require "rbconfig"
require "tmpdir"

LOAD = 'Dir["./test/**/*_test.rb"].sort.each { |file| require file }'.freeze

examples = Dir[File.join(__dir__, "..", "*", "test")].sort.map { |tests| File.expand_path("..", tests) }
unknown = ARGV - examples.map { |path| File.basename(path) }
abort "no example is named #{unknown.join(' or ')}" if unknown.any?

examples.select! { |path| ARGV.include?(File.basename(path)) } if ARGV.any?

runs = examples.map do |path|
  Thread.new do
    Dir.mktmpdir do |storage|
      Open3.capture2e({ "MASKS_DATABASE" => "sqlite", "EXAMPLE_STORAGE" => storage },
                      RbConfig.ruby, "-I", __dir__, "-e", LOAD, chdir: path)
    end
  end
end

failed = examples.zip(runs).reject do |path, run|
  output, status = run.value
  puts "\n== #{File.basename(path)}\n\n#{output}"
  status.success?
end

abort "\nfailed: #{failed.map { |path, _run| File.basename(path) }.join(' ')}" if failed.any?
