# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ConfigLoader do
  describe '.select_madison_beer_quote' do
    before do
      allow(described_class).to receive(:load_madison_beer_quotes).and_return(
        [{ 'text' => 'A', 'themes' => ['dominance'] }, { 'text' => 'B', 'themes' => ['waivers'] }]
      )
    end

    def pick(**options)
      described_class.select_madison_beer_quote(['dominance'], **options)[:text]
    end

    it 'prefers a themed quote, then any unused one, then the least recently used' do
      expect(pick).to eq('A')
      expect(pick(used: ['A'])).to eq('B')
      expect(pick(used: %w[B A])).to eq('B')
    end

    it 'keeps the quote already chosen for the week' do
      expect(pick(used: ['A'], keep: 'A')).to eq('A')
    end
  end
end
