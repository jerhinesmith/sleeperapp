# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe QuoteHistory do
  let(:dir) { Dir.mktmpdir }
  let(:path) { File.join(dir, 'quotes.yml') }

  after { FileUtils.remove_entry(dir) }

  it 'remembers quotes between runs' do
    described_class.new(path).record('2026', 3, 'Third quote')

    expect(described_class.new(path).quote_for('2026', 3)).to eq('Third quote')
  end

  it 'lists used quotes by when each was last used' do
    history = described_class.new(path)
    %w[A B A C].each.with_index(1) { |text, week| history.record(2026, week, text) }

    expect(history.used_in(2026)).to eq(%w[B A C])
    expect(history.used_in(2026, except_week: 4)).to eq(%w[B A])
  end
end
