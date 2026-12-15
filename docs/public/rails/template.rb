if %w[postgresql sqlite3 mysql trilogy].include?(options[:database])
  gem "masks", **(ENV["MASKS_TEMPLATE_GEM_PATH"] ? { path: ENV["MASKS_TEMPLATE_GEM_PATH"] } : {})

  after_bundle do
    generate "masks:install", "--at", "/auth"
  end
else
  say "masks runs on Postgres, SQLite, or MySQL, and this app uses #{options[:database]}. Start again with one of them:", :red
  say "  rails new #{app_name} -d postgresql -m https://masks.pages.dev/rails/template.rb", :red
end
