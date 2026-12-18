# frozen_string_literal: true

require "spec_helper"
require "chef/knife/proxmox_vm_snapshot_create"
require "knife-proxmox-ve/api"

RSpec.describe Chef::Knife::ProxmoxVmSnapshotCreate do
  subject(:command) { described_class.new(%w{web-01 before-upgrade}) }

  let(:api) { instance_double(Knife::Proxmox::Api) }
  let(:upid) { "UPID:pve1:00001234:00ABCDEF:00000000:qmsnapshot:101:knife@pve!automation:" }
  let(:vm) { { vmid: 101, node: "pve1", name: "web-01", status: "running" } }

  before do
    SharedConfig.install!
    # Fold mixlib-cli option defaults (--timeout 300, --vmstate false) into config, as
    # knife's real run path does via #configure_chef.
    command.merge_configs
    allow(command).to receive(:proxmox_api).and_return(api)
    allow(api).to receive(:find_vm).with("web-01").and_return(vm)
    allow(api).to receive(:create_snapshot).and_return(upid)
    allow(api).to receive(:wait_task).and_return(true)
    allow(command.ui).to receive(:info)
  end

  describe "#run" do
    it "creates the snapshot against the resolved VM's node and vmid" do
      command.run

      expect(api).to have_received(:create_snapshot)
        .with(node: "pve1", vmid: 101, snapname: "before-upgrade", description: nil, vmstate: false)
    end

    it "passes --description and --vmstate through" do
      command.config[:description] = "pre-upgrade"
      command.config[:vmstate] = true

      command.run

      expect(api).to have_received(:create_snapshot)
        .with(node: "pve1", vmid: 101, snapname: "before-upgrade", description: "pre-upgrade", vmstate: true)
    end

    it "waits for the snapshot task with the default 300s timeout" do
      command.run

      expect(api).to have_received(:wait_task).with(upid:, timeout: 300)
    end

    it "coerces a --timeout CLI override (String) to Integer" do
      command.config[:timeout] = "900"

      command.run

      expect(api).to have_received(:wait_task).with(upid:, timeout: 900)
    end

    it "reports the VM identity and the snapshot name" do
      allow(command).to receive(:msg_pair)

      command.run

      expect(command).to have_received(:msg_pair).with("VM name", "web-01")
      expect(command).to have_received(:msg_pair).with("VMID", 101)
      expect(command).to have_received(:msg_pair).with("Snapshot", "before-upgrade")
    end

    it "errors, shows usage and exits without both target arguments" do
      command.name_args = ["web-01"]
      allow(command.ui).to receive(:error)
      allow(command).to receive(:show_usage)

      expect { command.run }.to raise_error(SystemExit)
      expect(command.ui).to have_received(:error).with(/exactly NAME_OR_VMID SNAPNAME/)
      expect(command).to have_received(:show_usage)
      expect(api).not_to have_received(:create_snapshot)
    end

    it "errors, shows usage and exits with more than two target arguments" do
      command.name_args = %w{web-01 before-upgrade extra}
      allow(command.ui).to receive(:error)
      allow(command).to receive(:show_usage)

      expect { command.run }.to raise_error(SystemExit)
      expect(api).not_to have_received(:create_snapshot)
    end

    it "propagates a NotFoundError from VM resolution" do
      allow(api).to receive(:find_vm)
        .and_raise(Knife::Proxmox::NotFoundError.new("no qemu VM matches", status: 404))

      expect { command.run }.to raise_error(Knife::Proxmox::NotFoundError)
      expect(api).not_to have_received(:create_snapshot)
    end

    it "fatals on a non-integer --timeout before touching the API" do
      command.config[:timeout] = "soon"
      allow(command.ui).to receive(:fatal!).and_raise(SystemExit)

      expect { command.run }.to raise_error(SystemExit)
      expect(api).not_to have_received(:create_snapshot)
    end
  end

  describe "command wiring" do
    it "declares --description, --vmstate and --timeout" do
      expect(described_class.options[:description][:long]).to eq("--description TEXT")
      expect(described_class.options[:vmstate][:long]).to eq("--vmstate")
      expect(described_class.options[:vmstate][:default]).to eq(false)
      expect(described_class.options[:timeout][:default]).to eq(300)
    end

    it "mixes in Knife::ProxmoxBase via deps" do
      expect(described_class.ancestors).to include(Chef::Knife::ProxmoxBase)
    end

    it "sets the documented banner" do
      expect(described_class.banner).to eq("knife proxmox vm snapshot create NAME_OR_VMID SNAPNAME (options)")
    end
  end
end
