require "rake/testtask"

%w[test test:integration].each do |name|
  Rake::Task[name].clear if Rake::Task.task_defined?(name)
end

shard = lambda do |pattern|
  files = FileList[pattern]
  index, count = ENV["TEST_SHARD"].to_s.split("/").map(&:to_i)
  next files unless count.to_i > 1

  abort "TEST_SHARD is #{ENV['TEST_SHARD']}. Write it as 2/4, the second of four." unless index.between?(1, count)

  largest_first = files.to_a.sort_by { |file| [ -File.size(file), file ] }
  largest_first.select.with_index { |_, position| position % count == index - 1 }
end

{ "unit" => "unit", "integration" => "integration" }.each do |name, dir|
  Rake::TestTask.new("test:#{name}") do |t|
    t.libs = [ "../test" ]
    t.test_files = shard.call("../test/#{dir}/**/*_test.rb")
    t.warning = false
  end
end

Rake::TestTask.new(:test) do |t|
  t.libs = [ "../test" ]
  t.test_files = shard.call("../test/{unit,integration}/**/*_test.rb")
  t.warning = false
end
