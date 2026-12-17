# frozen_string_literal: true

require 'spec_helper'

RSpec.describe PlayoffBracket do
  # Ten teams, six in the playoffs. Teams 1 and 2 have byes; 7-10 are in the consolation bracket.
  let(:winners) do
    [
      { 'm' => 1, 'r' => 1, 't1' => 4, 't2' => 5 },
      { 'm' => 2, 'r' => 1, 't1' => 3, 't2' => 6 },
      { 'm' => 3, 'r' => 2, 't1' => 1, 't2' => nil, 't2_from' => { 'w' => 1 } },
      { 'm' => 4, 'r' => 2, 't1' => 2, 't2' => nil, 't2_from' => { 'w' => 2 } },
      { 'm' => 5, 'r' => 2, 'p' => 5, 't1_from' => { 'l' => 1 }, 't2_from' => { 'l' => 2 } },
      { 'm' => 6, 'r' => 3, 'p' => 1, 't1_from' => { 'w' => 3 }, 't2_from' => { 'w' => 4 } },
      { 'm' => 7, 'r' => 3, 'p' => 3, 't1_from' => { 'l' => 3 }, 't2_from' => { 'l' => 4 } }
    ]
  end
  let(:losers) do
    [
      { 'm' => 1, 'r' => 1, 't1' => 7, 't2' => 10 },
      { 'm' => 2, 'r' => 1, 't1' => 8, 't2' => 9 },
      { 'm' => 3, 'r' => 2, 'p' => 1, 't1_from' => { 'w' => 1 }, 't2_from' => { 'w' => 2 } },
      { 'm' => 4, 'r' => 2, 'p' => 3, 't1_from' => { 'l' => 1 }, 't2_from' => { 'l' => 2 } }
    ]
  end
  let(:owners) do
    (1..10).to_h { |id| [id, { 'display_name' => "owner#{id}", 'team_name' => "Team #{id}" }] }
  end
  # The lower roster id wins every round-one game
  let(:round_one_scores) { (3..10).map { |id| { 'roster_id' => id, 'points' => 200.0 - id } } }
  let(:league_service) do
    service = LeagueService.new('LEAGUE123')
    allow(service).to receive_messages(
      winners_bracket: winners, losers_bracket: losers, roster_owner_map: owners,
      rosters: Array.new(10), playoff_week_start: 15, matchups: round_one_scores
    )
    service
  end

  def bracket(completed_week)
    described_class.new(league_service, completed_week: completed_week)
  end

  def lines(summary)
    summary[:games].map do |game|
      teams = game[:teams].map { |team| team[:owner] || team[:description] }
      "#{game[:stage]}: #{teams.join(' vs. ')}"
    end
  end

  it 'separates round-one playoff games from consolation games' do
    expect(lines(bracket(14).week_summary(15))).to eq(
      ['Quarterfinal: owner4 vs. owner5', 'Quarterfinal: owner3 vs. owner6',
       'Consolation game: owner7 vs. owner10', 'Consolation game: owner8 vs. owner9']
    )
  end

  it 'lists the byes in round one only' do
    expect(bracket(14).week_summary(15)[:byes].map { |team| team[:owner] }).to eq(%w[owner1 owner2])
    expect(bracket(15).week_summary(16)[:byes]).to eq([])
  end

  it 'says who a team with a bye will play' do
    byes = bracket(14).week_summary(15)[:byes]

    expect(byes.map { |team| team[:next_opponent] })
      .to eq(['winner of owner4 vs. owner5', 'winner of owner3 vs. owner6'])
  end

  it 'resolves round two from scores before Sleeper records the results' do
    expect(lines(bracket(15).week_summary(16))).to eq(
      ['Semifinal: owner1 vs. owner4', 'Semifinal: owner2 vs. owner3',
       '5th-place game: owner5 vs. owner6', 'Last-place game: owner10 vs. owner9',
       'Consolation game: owner7 vs. owner8']
    )
  end

  it 'describes undecided teams instead of guessing' do
    expect(lines(bracket(14).week_summary(16)).first)
      .to eq('Semifinal: owner1 vs. winner of owner4 vs. owner5')
  end

  it "corrects for Sleeper's inverted losers bracket results" do
    # Sleeper stores the lower-scoring team as "w" here
    losers[0].merge!('w' => 7, 'l' => 10)
    losers[1].merge!('w' => 8, 'l' => 9)

    expect(lines(bracket(14).week_summary(16))).to include('Last-place game: owner7 vs. owner8')
  end

  it 'narrows the last-place race as consolation games finish' do
    expect(bracket(14).last_place_contenders).to contain_exactly(7, 8, 9, 10)
    expect(bracket(15).last_place_contenders).to contain_exactly(9, 10)
  end

  it 'finds the game two teams are playing' do
    expect(bracket(14).game_for(15, [5, 4])[:stage]).to eq('Quarterfinal')
    expect(bracket(14).game_for(15, [1, 2])).to be_nil
  end

  it 'returns nil outside the playoffs' do
    expect(bracket(13).week_summary(14)).to be_nil
    expect(bracket(17).week_summary(18)).to be_nil
  end
end
