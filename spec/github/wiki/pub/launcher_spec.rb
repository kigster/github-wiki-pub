# frozen_string_literal: true

require "stringio"

RSpec.describe Github::Wiki::Pub::Launcher do
  let(:stderr) { StringIO.new }
  let(:kernel) { class_double(Kernel, exit: nil) }

  it "exits 130 without a backtrace on Ctrl-C", :aggregate_failures do
    cli = instance_double(Dry::CLI)
    allow(cli).to receive(:call).and_raise(Interrupt)
    allow(Dry::CLI).to receive(:new).and_return(cli)

    described_class.new(["setup"], StringIO.new, StringIO.new, stderr, kernel).execute!

    expect(kernel).to have_received(:exit).with(130)
    expect(stderr.string).to eq("interrupted\n")
  end
end
