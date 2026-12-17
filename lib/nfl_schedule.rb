# frozen_string_literal: true

require 'date'
require_relative 'sleeper_api'

# Knows which days a week's NFL games are on, so lineup reminders name the real first game.
# Sleeper's schedule has dates but not kickoff times.
class NFLSchedule
  def initialize(season)
    @season = season
  end

  # nil when the schedule isn't available, because a recap is still useful without it
  def week_summary(week)
    games = games_in(week)
    return nil if games.empty?

    by_day = games.group_by { |game| game['date'] }.sort
    {
      first_game_day: format_day(by_day.first.first),
      days: by_day.map { |date, day_games| describe_day(date, day_games) }
    }
  rescue SleeperAPI::APIError => e
    warn "Warning: could not load the NFL schedule: #{e.message}" if $VERBOSE
    nil
  end

  private

  def games_in(week)
    SleeperAPI.nfl_schedule(@season).select { |game| game['week'] == week && game['date'] }
  end

  def describe_day(date, games)
    return "#{format_day(date)}: #{games.size} games" if games.size > 3

    "#{format_day(date)}: #{games.map { |game| "#{game['away']} at #{game['home']}" }.join(', ')}"
  end

  def format_day(date)
    Date.parse(date).strftime('%A, %B %-d')
  end
end
