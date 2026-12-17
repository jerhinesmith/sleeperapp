# frozen_string_literal: true

require 'spec_helper'

RSpec.describe LineupOptimizer do
  let(:positions) do
    { 'qb1' => ['QB'], 'qb2' => ['QB'], 'rb1' => ['RB'], 'rb2' => ['RB'], 'wr1' => ['WR'],
      'wr2' => ['WR'] }
  end
  let(:player_service) { instance_double(PlayerService) }
  let(:optimizer) { described_class.new(%w[QB RB WR FLEX BN BN], player_service) }

  before do
    allow(player_service).to receive(:player_positions) { |id| positions.fetch(id, []) }
  end

  it 'never starts a second quarterback, however well he scored' do
    points = { 'qb1' => 20.0, 'qb2' => 19.0, 'rb1' => 5.0, 'rb2' => 4.0, 'wr1' => 6.0 }

    expect(optimizer.best_total(points)).to eq(35.0)
    expect(optimizer.best_swap(%w[qb1 rb1 wr1 rb2], points)).to be_nil
  end

  it 'finds the most valuable legal swap' do
    points = { 'qb1' => 10.0, 'qb2' => 18.0, 'rb1' => 5.0, 'rb2' => 9.0, 'wr1' => 6.0,
               'wr2' => 7.0 }

    expect(optimizer.best_swap(%w[qb1 rb1 wr1 wr2], points))
      .to eq({ in: 'qb2', out: 'qb1', gain: 8.0 })
  end

  it 'allows a swap that needs another starter to move into the flex spot' do
    # rb2 can replace wr1 only if wr2 moves from FLEX to WR
    points = { 'qb1' => 10.0, 'rb1' => 5.0, 'wr1' => 1.0, 'wr2' => 7.0, 'rb2' => 9.0 }

    expect(optimizer.best_swap(%w[qb1 rb1 wr1 wr2], points))
      .to eq({ in: 'rb2', out: 'wr1', gain: 8.0 })
  end

  it 'can fill a slot that was left empty' do
    points = { 'qb1' => 10.0, 'rb1' => 5.0, 'wr1' => 6.0, 'rb2' => 9.0 }

    expect(optimizer.best_swap(%w[qb1 rb1 wr1 0], points)).to eq({ in: 'rb2', out: nil, gain: 9.0 })
  end
end
