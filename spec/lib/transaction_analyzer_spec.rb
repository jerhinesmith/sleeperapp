# frozen_string_literal: true

require 'spec_helper'

RSpec.describe TransactionAnalyzer do
  let(:player_service) { instance_double(PlayerService, player_positions: ['K']) }
  let(:league_service) { LeagueService.new('LEAGUE123') }
  let(:season_start) { Date.new(2026, 9, 9) }
  let(:moves) { { 13 => [], 14 => [] } }
  let(:result) { described_class.new(player_service, league_service).analyze_transactions(14) }

  before do
    allow(player_service).to receive(:player_name) { |id| "Player #{id}" }
    allow(league_service).to receive_messages(
      season_start_date: season_start,
      roster_owner_map: { 1 => { 'display_name' => 'alpha' }, 2 => { 'display_name' => 'beta' } },
      matchups: [{ 'roster_id' => 1, 'starters' => ['a'],
                   'players_points' => { 'a' => 13.0, 'b' => 5.0 } }]
    )
    allow(league_service).to receive(:transactions) { |week| moves.fetch(week) }
  end

  def move(player_id, processed, roster_id: 1, week: 14, status: 'complete')
    { 'type' => 'waiver', 'status' => status, 'leg' => week,
      'status_updated' => Time.parse(processed).to_i * 1000, 'adds' => { player_id => roster_id },
      'drops' => nil, 'metadata' => { 'notes' => 'Claimed by another owner.' } }
  end

  def added
    result[:moves].flat_map { |entry| entry[:added].map { |player| player[:name] } }
  end

  it "counts claims processed after one week's games toward the next week" do
    moves[13] = [move('a', '2026-12-09 08:09 UTC', week: 13)]
    moves[14] = [move('b', '2026-12-13 17:00 UTC'), move('c', '2026-12-16 08:09 UTC')]

    expect(added).to eq(['Player a', 'Player b'])
  end

  it 'keeps failed claims out of the moves and the counts' do
    moves[14] = [move('a', '2026-12-10 08:00 UTC'),
                 move('b', '2026-12-10 08:00 UTC', roster_id: 2, status: 'failed')]

    expect(result[:players_added_by_manager]).to eq('alpha' => 1)
    expect(result[:failed_claims])
      .to contain_exactly(include(owner: 'beta', reason: 'Claimed by another owner.'))
  end

  it 'reports whether each pickup was used and what he scored' do
    moves[14] = %w[a b c].map { |id| move(id, '2026-12-10 08:00 UTC') }
    used = result[:moves].map { |entry| entry[:added].first.slice(:used, :points) }

    expect(used).to eq([{ used: 'started', points: 13.0 }, { used: 'on the bench', points: 5.0 },
                        { used: 'not on the roster for the games' }])
  end

  context 'with a league from another season' do
    let(:season_start) { nil }

    it "falls back to Sleeper's own week" do
      moves[13] = [move('a', '2025-12-09 08:09 UTC', week: 13)]
      moves[14] = [move('b', '2025-12-16 08:09 UTC')]

      expect(added).to eq(['Player b'])
    end
  end
end
