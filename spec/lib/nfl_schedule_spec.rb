# frozen_string_literal: true

require 'spec_helper'

RSpec.describe NFLSchedule do
  let(:schedule) { described_class.new('2026') }

  def game(date, away, home, week: 15)
    { 'week' => week, 'date' => date, 'away' => away, 'home' => home }
  end

  it 'lists game days in order, starting with the first' do
    allow(SleeperAPI).to receive(:nfl_schedule).with('2026').and_return(
      [game('2026-12-19', 'SEA', 'PHI'), game('2026-12-17', 'SF', 'LAC'),
       game('2026-12-10', 'A', 'B', week: 14)]
    )

    expect(schedule.week_summary(15)).to eq(
      first_game_day: 'Thursday, December 17',
      days: ['Thursday, December 17: SF at LAC', 'Saturday, December 19: SEA at PHI']
    )
  end

  it 'returns nil when the schedule cannot be loaded' do
    allow(SleeperAPI).to receive(:nfl_schedule).and_raise(SleeperAPI::APIError)

    expect(schedule.week_summary(15)).to be_nil
  end
end
