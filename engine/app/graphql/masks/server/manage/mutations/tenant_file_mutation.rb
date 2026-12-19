module Masks
  module Server
    module Manage
      module Mutations
        class TenantFileMutation < BaseMutation
          private

            def reading(file)
              yield Masks::Server::Declared::Import.uploaded(Current.tenant, file, by: viewer)
            rescue Masks::Server::Declared::Invalid => e
              refuse!(e.message)
            end
        end
      end
    end
  end
end
