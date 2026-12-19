module Masks
  module Server
    class Actor
      module PosixAccount
        extend ActiveSupport::Concern

        included do
          has_many :ssh_keys, -> { order(:created_at, :id) }, dependent: :delete_all

          before_validation :follow_uid, if: -> { will_save_change_to_uid_number? && uid_number }

          validate :posix_ids_are_kept
          validate :uid_is_free, if: -> { will_save_change_to_uid_number? && uid_number }
          validate :gid_is_free, if: -> { will_save_change_to_gid_number? && gid_number }
          validates :home_directory, format: { with: Posix::HOME, message: "is an absolute path" }, length: { maximum: 255 }, allow_nil: true
          validates :login_shell, format: { with: Posix::SHELL, message: "is an absolute path" }, length: { maximum: 255 }, allow_nil: true
          validate :home_stays_put, if: :home_directory

          normalizes :home_directory, :login_shell, with: ->(value) { value.to_s.strip.presence }

          after_save :claim_posix_ids, if: -> { saved_change_to_uid_number? || saved_change_to_gid_number? }
          after_commit :settle_posix_ids, on: %i[create update], if: -> { uid_number.nil? && saved_change_to_nickname? }
        end

        def posix?(group_keys = Group.where(key: nickname.to_s.downcase).pluck(:key))
          uid_number.present? && gid_number.present? && Posix.name?(nickname) && group_keys.exclude?(nickname.downcase)
        end

        def home
          home_directory || "/home/#{nickname}"
        end

        def shell
          login_shell || Posix::DEFAULT_SHELL
        end

        def login_name_kept?
          tenant.ldap_posix? && uid_number.present?
        end

        private

          def follow_uid
            return unless gid_number.nil? || (gid_number == uid_number_in_database && !will_save_change_to_gid_number?)

            self.gid_number = uid_number
            @shadowed = PosixId.where(kind: PosixId::GID, number: uid_number).where.not(group_id: nil).exists?
          end

          def posix_ids_are_kept
            @shadowed = nil unless will_save_change_to_gid_number?
            errors.add(:uid_number, "cannot be removed") if uid_number.nil? && uid_number_in_database
            errors.add(:gid_number, "cannot be removed") if gid_number.nil? && gid_number_in_database
          end

          def uid_is_free
            PosixId.refusal(PosixId::UID, uid_number, actor: self)&.then { |refusal| errors.add(:uid_number, refusal) }
          end

          def gid_is_free
            return errors.add(:gid_number, "#{gid_number} belongs to a group, so give this account a gid number of its own") if @shadowed

            return if gid_number == uid_number && errors.include?(:uid_number)

            PosixId.refusal(PosixId::GID, gid_number, actor: self)&.then { |refusal| errors.add(:gid_number, refusal) }
          end

          def home_stays_put
            errors.add(:home_directory, "is an absolute path") if home_directory.split("/").intersect?(%w[. ..])
          end

          def claim_posix_ids
            PosixId.claim!(PosixId::UID, uid_number, actor: self) if uid_number
            PosixId.claim!(PosixId::GID, gid_number, actor: self) if gid_number
          end

          def settle_posix_ids
            Posix.settle!(tenant)
          end
      end
    end
  end
end
