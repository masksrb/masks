if options[:database] == "postgresql"
  gem "masks", **(ENV["MASKS_TEMPLATE_GEM_PATH"] ? { path: ENV["MASKS_TEMPLATE_GEM_PATH"] } : {})

  after_bundle do
    generate "masks:install", "--at", "/auth"
  end
else
  say "masks needs Postgres, and this app uses #{options[:database]}. Start again with -d postgresql:", :red
  say "  rails new #{app_name} -d postgresql -m https://masks.pages.dev/rails/template.rb", :red
end
