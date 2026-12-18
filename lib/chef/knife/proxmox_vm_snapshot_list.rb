# frozen_string_literal: true

require "chef/knife"
require_relative "helpers/proxmox_base"

class Chef
  class Knife
    # `knife proxmox vm snapshot list NAME_OR_VMID` — list a VM's snapshots. Read-only: a
    # single round-trip rendered through knife's display pipeline so --format json|yaml
    # works out of the box. The target is a VM name or numeric vmid; an ambiguous name
    # (Proxmox does not enforce unique names) is an error, never a guess.
    class ProxmoxVmSnapshotList < Chef::Knife
      banner "knife proxmox vm snapshot list NAME_OR_VMID (options)"

      deps do
        require "knife-proxmox-ve/api"
        require_relative "helpers/proxmox_base"
      end

      include Knife::ProxmoxBase

      def run
        unless name_args.length == 1
          ui.error("knife proxmox vm snapshot list takes exactly one VM NAME_OR_VMID")
          show_usage
          exit 1
        end

        vm = proxmox_api.find_vm(name_args.first)
        rows = proxmox_api.list_snapshots(node: vm[:node], vmid: vm[:vmid])
        # Keep the raw epoch for json/yaml (scripting); humanize only the rendered table.
        rows = rows.map { |row| humanize(row) } unless ui.interchange?
        ui.output(format_for_display(rows))
      end

      private

      def humanize(row)
        row.merge(snaptime: human_time(row[:snaptime]))
      end

      # Render a Unix timestamp as a local time string. nil passes through unchanged (a
      # snapshot always has one, but never invent a value for a field that is absent).
      def human_time(epoch)
        return epoch if epoch.nil?

        Time.at(epoch.to_i).to_s
      end
    end
  end
end
