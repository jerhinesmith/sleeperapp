# frozen_string_literal: true

require 'spec_helper'

RSpec.describe PlayoffPicture do
  # Two of four teams qualify. After week 2: A 2-0, B 1-1 (205), C 1-1 (200), D 0-2.
  let(:games) do
    [game(1, 'A', 110, 'B', 105), game(1, 'C', 100, 'D', 90),
     game(2, 'A', 101, 'C', 100), game(2, 'B', 100, 'D', 80)]
  end
  let(:swap) { { gain: 4.0, description: 'X over Y' } }

  def game(week, winner, winner_points, loser, loser_points)
    SeasonFacts::Game.new(week: week, winner: winner, winner_points: winner_points.to_f,
                          loser: loser, loser_points: loser_points.to_f)
  end

  def lines(decisive_swaps = {})
    described_class.new(games: games, playoff_teams: 2, decisive_swaps: decisive_swaps,
                        names: %w[A B C D].to_h { |id| [id, id] }).lines
  end

  it 'breaks ties on total points' do
    expect(lines.first).to eq('Made the playoffs, in seed order: A, B')
  end

  it 'names the teams that were one win short' do
    expect(lines).to include('C missed the playoffs by one win')
    expect(lines.join).not_to include('D missed the playoffs')
  end

  it 'reports a lineup choice that would have changed the field' do
    expect(lines('C' => swap).last).to eq(
      'If C had started X over Y, C would have beaten A, ' \
      'and C would have made the playoffs instead of B'
    )
  end

  it 'reports when the lineup choice would have put a third team in' do
    expect(lines('D' => swap).last)
      .to end_with('D would have beaten B, and C would have made the playoffs instead of B')
  end

  it 'ignores a lineup choice that would not have changed the field' do
    games[2..] = [game(2, 'A', 101, 'D', 80), game(2, 'B', 100, 'C', 95)]

    expect(lines('D' => swap).join).not_to include('If D')
  end
end
