# frozen_string_literal: true

require "spec_helper"
require "chef/knife/proxmox_vm_snapshot_list"
require "knife-proxmox-ve/api"

RSpec.describe Chef::Knife::ProxmoxVmSnapshotList do
  subject(:command) { described_class.new(["web-01"]) }

  let(:vm) { { vmid: 101, node: "pve1", name: "web-01", status: "running" } }

  # Rows spanning two snapshots, exactly as Api#list_snapshots returns them.
  let(:rows) do
    [
      { name: "before-upgrade", description: "pre-upgrade", parent: nil,
        snaptime: 1_700_000_000, vmstate: false },
      { name: "with-ram", description: nil, parent: "before-upgrade",
        snaptime: 1_700_003_600, vmstate: true },
    ]
  end

  let(:api) { instance_double(Knife::Proxmox::Api) }

  before do
    SharedConfig.install!
    allow(command).to receive(:proxmox_api).and_return(api)
    allow(api).to receive(:find_vm).with("web-01").and_return(vm)
    allow(api).to receive(:list_snapshots).with(node: "pve1", vmid: 101).and_return(rows)
    allow(command.ui).to receive(:output)
  end

  describe "#run" do
    it "resolves the VM and lists its snapshots" do
      command.run

      expect(api).to have_received(:find_vm).with("web-01")
      expect(api).to have_received(:list_snapshots).with(node: "pve1", vmid: 101)
    end

    it "renders snaptime as a human-readable local time in table output" do
      expect(command.ui).to receive(:output).with([
        rows[0].merge(snaptime: Time.at(1_700_000_000).to_s),
        rows[1].merge(snaptime: Time.at(1_700_003_600).to_s),
      ])

      command.run
    end

    it "keeps the raw epoch for json/yaml output (scripting)" do
      command.ui.config[:format] = "json"

      expect(command.ui).to receive(:output).with(rows)

      command.run
    end

    it "errors, shows usage and exits without a target argument" do
      command.name_args = []
      allow(command.ui).to receive(:error)
      allow(command).to receive(:show_usage)

      expect { command.run }.to raise_error(SystemExit)
      expect(command.ui).to have_received(:error).with(/exactly one VM NAME_OR_VMID/)
      expect(command).to have_received(:show_usage)
    end

    it "errors, shows usage and exits with more than one target argument" do
      command.name_args = %w{web-01 web-02}
      allow(command.ui).to receive(:error)
      allow(command).to receive(:show_usage)

      expect { command.run }.to raise_error(SystemExit)
      expect(api).not_to have_received(:list_snapshots)
    end

    it "propagates a NotFoundError from VM resolution" do
      allow(api).to receive(:find_vm)
        .and_raise(Knife::Proxmox::NotFoundError.new("no qemu VM matches", status: 404))

      expect { command.run }.to raise_error(Knife::Proxmox::NotFoundError)
      expect(api).not_to have_received(:list_snapshots)
    end
  end

  describe "command wiring" do
    it "mixes in Knife::ProxmoxBase via deps" do
      expect(described_class.ancestors).to include(Chef::Knife::ProxmoxBase)
    end

    it "sets the documented banner" do
      expect(described_class.banner).to eq("knife proxmox vm snapshot list NAME_OR_VMID (options)")
    end
  end
end
