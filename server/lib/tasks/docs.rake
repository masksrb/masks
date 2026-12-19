require "masks/server/schema_reference"

namespace :docs do
  desc "Write the /manage reference page and the SDL its explorer reads"
  task reference: :environment do
    docs = File.expand_path("../../../docs", __dir__)

    File.open("#{docs}/src/content/docs/reference/manage.mdx", "w") do |page|
      page.puts Masks::Server::SchemaReference.new(Masks::Server::ManageSchema).page
    end

    File.open("#{docs}/src/assets/manage.graphql", "w") do |sdl|
      sdl.puts Masks::Server::ManageSchema.to_definition.strip
    end

    environment = "#{docs}/src/content/docs/reference/environment.mdx"
    table = [ "| Variable | Limit | Default | Counts |", "| --- | --- | --- | --- |", *Masks::Server::Throttle.reference ]
    page = File.read(environment).sub(%r{\{/\* limits \*/\}.*\{/\* /limits \*/\}}m, "{/* limits */}\n#{table.join("\n")}\n{/* /limits */}")
    File.write(environment, page)

    problems = Masks::Server::Declared::Keys.problems_in(File.read("#{docs}/src/content/docs/reference/tenant-file.mdx"))
    abort problems.join("\n") if problems.any?
  end
end
