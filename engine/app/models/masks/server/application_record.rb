module Masks
  module Server
    class ApplicationRecord < ActiveRecord::Base
      self.abstract_class = true

      connects_to database: { writing: Server.config.database, reading: Server.config.database } if Server.config.database

      before_create :generate_uuid, if: -> { has_attribute?(:uuid) && uuid.nil? && Dialect.mysql? }

      def self.model_name
        @_model_name ||= ActiveModel::Name.new(self, nil, name.delete_prefix("Masks::Server::"))
      end

      def self.encrypts(*names, **options)
        super(*names, **options.reverse_merge(key_provider: Server.key_provider))
      end

      def self.validate_column_size(name) = Dialect.mysql? ? nil : super
      private_class_method :validate_column_size

      private

        def generate_uuid
          self.uuid = SecureRandom.uuid
        end
    end
  end
end
