module Masks
  module Server
    module Posix
      LOWEST = 1000
      HIGHEST = (2**31) - 2
      FIRST = 10_000
      KEPT_BACK = (60_001..65_535)
      NAME = /\A[a-z_][a-z0-9_.-]{0,31}\z/i
      HOME = %r{\A(?:/[A-Za-z0-9._@+-]+)+\z}
      SHELL = %r{\A(?:/[A-Za-z0-9._+-]+)+\z}
      DEFAULT_SHELL = "/bin/bash".freeze
      SYSTEM_ACCOUNTS = %w[
        root toor daemon bin sys sync games man lp mail news uucp proxy www-data www backup list irc gnats nobody nogroup
        adm admin administrator operator halt shutdown ftp http apache nginx caddy haproxy git svn postgres postgresql mysql
        mariadb mongodb redis memcache memcached rabbitmq elasticsearch opensearch docker containerd podman dockerroot
        sshd _sshd ssh messagebus dbus polkitd avahi colord rtkit pulse pipewire saned usbmux tss uuidd tcpdump landscape
        dnsmasq named bind unbound ntp ntpd chrony _chrony postfix dovecot dovenull exim debian-exim opendkim rpc rpcuser
        nfsnobody statd _rpc _apt sssd nslcd nscd ldap openldap radvd syslog rsyslog systemd-network systemd-resolve
        systemd-timesync systemd-coredump systemd-oom systemd-journal systemd-bus-proxy libvirt-qemu qemu kvm vboxadd
        ubuntu debian centos fedora ec2-user rocky almalinux alma arch alpine opc core cloud-user azureuser vagrant pi
        user guest ansible jenkins gitlab-runner prometheus grafana zabbix nagios telegraf influxdb tomcat minio guest
      ].uniq.freeze
      SYSTEM_GROUPS = %w[
        sudo sudoers wheel lxd lxc incus incus-admin libvirt libvirtd disk shadow utmp tty kmem mem
        input video audio render dialout cdrom floppy tape plugdev netdev bluetooth lpadmin sambashare wireshark
        ssh_keys _ssh crontab sgx
      ].freeze
      RESERVED = (SYSTEM_ACCOUNTS | SYSTEM_GROUPS).freeze

      class << self
        def name?(nickname)
          servable?(nickname)
        end

        def group_name?(key)
          servable?(key)
        end

        def settle!(tenant = Current.tenant)
          return unless tenant.ldap_posix? && waiting?

          Tenant.transaction do
            Tenant.lock.where(id: tenant.id).pick(:id)

            numbers = PosixId.free
            people.each { |actor| allocate_person(actor, numbers) }
            groups.each { |group| allocate_group(group, numbers) }
          end
        end

        private

          def servable?(name)
            name.to_s.match?(NAME) && RESERVED.exclude?(name.to_s.downcase)
          end

          def waiting?
            people.any? || groups.any?
          end

          def people
            Actor.where(uid_number: nil).where.not(nickname: nil).order(:id).select { |actor| name?(actor.nickname) }
          end

          def groups
            Group.where(gid_number: nil).order(:id).select { |group| group_name?(group.key) }
          end

          def allocate_person(actor, numbers)
            number = numbers.next

            PosixId.create!(kind: PosixId::UID, number: number, actor: actor, allocated: true)
            PosixId.create!(kind: PosixId::GID, number: number, actor: actor, allocated: true) if actor.gid_number.nil?
            actor.update_columns(uid_number: number, gid_number: actor.gid_number || number)
          end

          def allocate_group(group, numbers)
            number = numbers.next

            PosixId.create!(kind: PosixId::GID, number: number, group: group, allocated: true)
            group.update_columns(gid_number: number)
          end
      end
    end
  end
end
