# frozen_string_literal: true

require "chef/knife"
require_relative "helpers/proxmox_base"

class Chef
  class Knife
    # `knife proxmox vm snapshot create NAME_OR_VMID SNAPNAME` — snapshot a VM and wait
    # for the snapshot task. --vmstate also dumps the VM's RAM, so a rollback resumes a
    # live state instead of a disk-only, crash-consistent one — it takes much longer and
    # needs free space on the VM's storage for the dump, so raise --timeout with it. The
    # target is a VM name or numeric vmid; an ambiguous name (Proxmox does not enforce
    # unique names) is an error, never a guess.
    class ProxmoxVmSnapshotCreate < Chef::Knife
      banner "knife proxmox vm snapshot create NAME_OR_VMID SNAPNAME (options)"

      deps do
        require "knife-proxmox-ve/api"
        require_relative "helpers/proxmox_base"
      end

      include Knife::ProxmoxBase

      option :description,
        long:        "--description TEXT",
        description: "Snapshot description stored on Proxmox"

      option :vmstate,
        long:        "--vmstate",
        description: "Also dump the VM's RAM (slower; needs free space on its storage)",
        boolean:     true,
        default:     false

      option :timeout,
        long:        "--timeout SECONDS",
        description: "Seconds to wait for the snapshot task (default 300)",
        default:     300

      def run
        unless name_args.length == 2
          ui.error("knife proxmox vm snapshot create takes exactly NAME_OR_VMID SNAPNAME")
          show_usage
          exit 1
        end

        timeout = snapshot_timeout
        vm = proxmox_api.find_vm(name_args.first)
        snapname = name_args[1]

        upid = proxmox_api.create_snapshot(
          node: vm[:node], vmid: vm[:vmid], snapname:,
          description: config[:description], vmstate: config[:vmstate]
        )
        proxmox_api.wait_task(upid:, timeout:)

        msg_pair("VM name", vm[:name])
        msg_pair("VMID", vm[:vmid])
        msg_pair("Snapshot", snapname)
      end

      private

      # A CLI override arrives as a String; wait_task's deadline arithmetic needs an
      # Integer.
      def snapshot_timeout
        value = config[:timeout]
        int = Integer(value.to_s, 10)
        ui.fatal!("--timeout must be greater than 0 (got #{int})") unless int > 0
        int
      rescue ArgumentError
        ui.fatal!("--timeout must be an integer (got #{value.inspect})")
      end
    end
  end
end
