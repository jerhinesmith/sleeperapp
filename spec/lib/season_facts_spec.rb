# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SeasonFacts do
  let(:player_service) do
    instance_double(PlayerService, player_positions: ['QB'], player_name: 'Some Player')
  end
  let(:league_service) do
    service = LeagueService.new('LEAGUE123')
    owners = (1..4).to_h { |id| [id, { 'display_name' => "owner#{id}" }] }
    allow(service).to receive_messages(
      roster_owner_map: owners, roster_positions: %w[QB BN],
      playoff_week_start: playoff_week, playoff_team_count: 2
    )
    weeks.each { |week, teams| allow(service).to receive(:matchups).with(week).and_return(teams) }
    service
  end
  let(:playoff_week) { 15 }
  let(:weeks) do
    { 1 => [team(1, 1, 150), team(1, 2, 60), team(2, 3, 100), team(2, 4, 99)],
      2 => [team(1, 1, 110), team(1, 3, 100), team(2, 2, 90), team(2, 4, 80)],
      3 => [team(1, 1, 80), team(1, 2, 120, bench: 5), team(2, 3, 95, bench: 101),
            team(2, 4, 100)] }
  end
  let(:facts) { described_class.new(league_service, player_service, 3).to_h(next_pairs: [[1, 3]]) }

  def team(matchup_id, roster_id, points, bench: 0)
    { 'matchup_id' => matchup_id, 'roster_id' => roster_id, 'points' => points,
      'starters' => ["s#{roster_id}"],
      'players_points' => { "s#{roster_id}" => points, "b#{roster_id}" => bench } }
  end

  it "ranks this week's margin against the season and lists earlier meetings" do
    expect(facts[:this_week].first)
      .to include('owner2 beat owner1 120.00-80.00, margin 40.00 (#2 biggest margin of 6 games')
      .and include('Week 1, owner1 beat owner2 150.00-60.00')
  end

  it 'keeps season records in order' do
    records = facts[:season_records]

    expect(records[:biggest_margins].first).to start_with('Week 1: owner1 beat owner2')
    expect(records[:highest_scores].first).to eq('owner1 150.00 (Week 1)')
  end

  it 'reports streaks of two or more' do
    expect(facts[:streaks]).to contain_exactly('owner2 has won 2 straight',
                                               'owner3 has lost 2 straight')
  end

  it "looks up the history of next week's opponents" do
    expect(facts[:next_week_history]).to eq(
      ['Earlier meetings between owner1 and owner3: ' \
       'Week 2, owner1 beat owner3 110.00-100.00.']
    )
  end

  it 'says whether a lineup change would have won the game' do
    decision = facts[:lineup_decisions].find { |line| line.start_with?('owner3') }

    expect(decision).to include('That one change would have won the game by 1.00.')
  end

  it 'leaves out the playoff picture until the last week of the regular season' do
    expect(facts).not_to have_key(:playoff_picture)
  end

  context 'when the playoffs start next week' do
    let(:playoff_week) { 4 }

    it 'describes how the field was decided' do
      expect(facts[:playoff_picture].first).to start_with('Made the playoffs, in seed order:')
    end
  end

  it 'ignores games that have not been played and teams without an opponent' do
    weeks[3] = [team(1, 1, 0), team(1, 2, 0), team(nil, 3, 50), team(nil, 4, 60)]

    expect(facts[:this_week]).to be_empty
  end
end
