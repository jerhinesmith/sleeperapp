# frozen_string_literal: true

require 'date'
require 'time'

# Lists the roster moves that could have affected a given week's games.
#
# Sleeper files a move under the week it was requested in, so claims made after Monday night
# appear under the week that just finished. Those count toward the next week here.
class TransactionAnalyzer
  # Monday night games are over by early Tuesday morning in the US
  GAMES_OVER_HOUR_UTC = 12
  SECONDS_PER_WEEK = 7 * 24 * 3600

  def initialize(player_service, league_service)
    @player_service = player_service
    @league_service = league_service
  end

  def analyze_transactions(week)
    moves, failed = moves_for(week).partition { |move| move['status'] == 'complete' }

    {
      players_added_by_manager: count_adds(moves),
      moves: moves.map { |move| describe_move(move, week) },
      failed_claims: failed.map { |move| describe_failed_claim(move) }
    }
  end

  private

  def moves_for(week)
    weeks = week > 1 ? [week - 1, week] : [week]
    moves = weeks.flat_map { |number| @league_service.transactions(number) }
    moves.select { |move| counts_toward?(move, week) }.sort_by { |move| processed_at(move) }
  end

  def counts_toward?(move, week)
    games_over = games_over_at(week)
    # Without season dates, fall back to the week Sleeper assigned
    return move['leg'] == week unless games_over

    processed = processed_at(move)
    opens = week == 1 ? Time.at(0) : games_over - SECONDS_PER_WEEK
    processed > opens && processed <= games_over
  end

  # A claim takes effect when waivers run, not when it was requested
  def processed_at(move)
    Time.at((move['status_updated'] || move['created']).to_i / 1000)
  end

  # The Tuesday after the week's games. nil for seasons other than the current one.
  def games_over_at(week)
    start = @league_service.season_start_date
    return nil unless start

    tuesday = start + ((2 - start.wday) % 7)
    Time.utc(tuesday.year, tuesday.month, tuesday.day, GAMES_OVER_HOUR_UTC) +
      ((week - 1) * SECONDS_PER_WEEK)
  end

  def count_adds(moves)
    counts = moves.flat_map { |move| (move['adds'] || {}).values }.tally
    counts.sort_by { |_roster_id, count| -count }.to_h.transform_keys { |id| owner(id) }
  end

  def describe_move(move, week)
    {
      type: move['type'],
      processed_at: processed_at(move).utc.iso8601,
      added: (move['adds'] || {}).map do |player_id, roster_id|
        { owner: owner(roster_id), **player(player_id), **usage(player_id, roster_id, week) }
      end,
      dropped: (move['drops'] || {}).map do |player_id, roster_id|
        { owner: owner(roster_id), **player(player_id) }
      end
    }
  end

  def describe_failed_claim(move)
    player_id, roster_id = (move['adds'] || {}).first
    { owner: owner(roster_id), **player(player_id), reason: move.dig('metadata', 'notes') }
  end

  # What the pickup did for the new team this week
  def usage(player_id, roster_id, week)
    team = @league_service.matchups(week).find { |entry| entry['roster_id'] == roster_id.to_i }
    points = team&.dig('players_points', player_id.to_s)
    return { used: 'not on the roster for the games' } unless points

    started = (team['starters'] || []).include?(player_id.to_s)
    { used: started ? 'started' : 'on the bench', points: points.to_f.round(2) }
  end

  def player(player_id)
    { name: @player_service.player_name(player_id),
      position: @player_service.player_positions(player_id).join('/') }
  end

  def owner(roster_id)
    @league_service.roster_owner_map.dig(roster_id.to_i, 'display_name') || 'Unknown'
  end
end
