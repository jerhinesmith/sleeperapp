# frozen_string_literal: true

require 'time'
require_relative 'sleeper_api'
require_relative 'player_service'
require_relative 'league_service'
require_relative 'matchup_analyzer'
require_relative 'transaction_analyzer'
require_relative 'nfl_schedule'
require_relative 'playoff_bracket'
require_relative 'season_facts'

# Main class that coordinates all services to generate the weekly summary
class WeeklySummaryGenerator
  def initialize(league_id, cache_dir: '.sleeper_cache')
    @league_id = league_id
    @player_service = PlayerService.new(cache_dir: cache_dir)
    @league_service = LeagueService.new(league_id)
    @matchup_analyzer = MatchupAnalyzer.new(@player_service, @league_service)
    @transaction_analyzer = TransactionAnalyzer.new(@player_service, @league_service)
  end

  def generate_summary(week = nil)
    week ||= @league_service.current_nfl_week
    puts "Generating summary for week #{week}..." if $VERBOSE

    @bracket = PlayoffBracket.new(@league_service, completed_week: week)
    next_week_preview = generate_next_week_preview(week + 1)

    {
      league_id: @league_id,
      week: week,
      generated_at: Time.now.iso8601,
      league_info: extract_league_info,
      matchups: generate_matchup_summaries(week),
      next_week_matchups: next_week_preview,
      next_week_schedule: generate_next_week_schedule(week, next_week_preview),
      transactions: generate_transaction_summary(week),
      standings: generate_standings,
      last_place_watch: generate_last_place_watch(week),
      season_facts: generate_season_facts(week, next_week_preview),
      playoffs: generate_playoff_summary(week)
    }.compact
  rescue SleeperAPI::APIError => e
    puts "Error generating summary: #{e.message}" if $VERBOSE
    raise
  end

  private

  def format_standing_entry(roster, index, roster_map)
    owner_info = roster_map[roster['roster_id'].to_i]
    settings = roster['settings'] || {}

    {
      rank: index + 1,
      roster_id: roster['roster_id'].to_i,
      owner: owner_info&.dig('display_name') || 'Unknown',
      team_name: owner_info&.dig('team_name') || 'Unknown',
      wins: settings['wins'] || 0,
      losses: settings['losses'] || 0,
      ties: settings['ties'] || 0,
      points_for: calculate_total_points(settings, 'fpts', 'fpts_decimal').round(2),
      points_against: calculate_total_points(settings, 'fpts_against',
                                             'fpts_against_decimal').round(2)
    }
  end

  def calculate_total_points(settings, base_field, decimal_field)
    base = (settings[base_field] || 0).to_f
    decimal = (settings[decimal_field] || 0).to_f / 100
    base + decimal
  end

  def extract_league_info
    info = @league_service.league_info
    {
      name: info['name'],
      total_rosters: info['total_rosters'],
      season: info['season'],
      status: info['status']
    }
  end

  def generate_matchup_summaries(week)
    matchups_data = @league_service.matchups(week)
    @matchup_analyzer.analyze_matchups(matchups_data).map do |matchup|
      game = @bracket.game_for(week, matchup[:teams].map { |team| team[:roster_id] })
      game ? matchup.merge(game.slice(:stage, :stakes)) : matchup
    end
  end

  def generate_transaction_summary(week)
    { week: week, **@transaction_analyzer.analyze_transactions(week) }
  end

  def generate_standings
    standings = @league_service.team_standings
    roster_map = @league_service.roster_owner_map

    standings.map.with_index do |roster, index|
      format_standing_entry(roster, index, roster_map)
    end
  end

  def generate_next_week_preview(next_week)
    return generate_playoff_preview(next_week) if @league_service.in_playoffs?(next_week)

    puts "Fetching next week (#{next_week}) matchups for preview..." if $VERBOSE

    begin
      next_week_data = @league_service.matchups(next_week)
      return nil if next_week_data.nil? || next_week_data.empty?

      # Group matchups and format them for preview
      grouped_matchups = next_week_data.group_by { |m| m['matchup_id'] }

      preview_matchups = grouped_matchups.keys.compact.sort.map do |matchup_id|
        teams_data = grouped_matchups[matchup_id]
        next if teams_data.length != 2 # Skip incomplete matchups

        format_preview_matchup(matchup_id, teams_data)
      end.compact

      {
        week: next_week,
        matchups: preview_matchups,
        total_matchups: preview_matchups.length
      }
    rescue SleeperAPI::APIError => e
      puts "Could not fetch next week matchups: #{e.message}" if $VERBOSE
      nil
    end
  end

  # Nobody has a lineup to set once the fantasy season is over
  def generate_next_week_schedule(week, next_week_preview)
    return nil unless next_week_preview

    NFLSchedule.new(@league_service.league_info['season']).week_summary(week + 1)
  end

  # Sleeper leaves later playoff rounds unpaired until they start, so use the bracket
  def generate_playoff_preview(next_week)
    round = @bracket.week_summary(next_week)
    return nil unless round

    { week: next_week, matchups: round[:games], total_matchups: round[:games].length }
  end

  def format_preview_matchup(matchup_id, teams_data)
    roster_map = @league_service.roster_owner_map

    teams = teams_data.map do |team_data|
      roster_id = team_data['roster_id'].to_i
      owner_info = roster_map[roster_id]

      {
        roster_id: roster_id,
        owner: owner_info&.dig('display_name') || 'Unknown',
        team_name: owner_info&.dig('team_name') || 'Unknown'
      }
    end

    {
      matchup_id: matchup_id,
      teams: teams
    }
  end

  # Present from the week before the playoffs start, because that recap previews round one
  def generate_playoff_summary(week)
    this_week = @bracket.week_summary(week)
    next_week = @bracket.week_summary(week + 1)
    return nil unless this_week || next_week

    contenders = @league_service.last_place_teams_among(@bracket.last_place_contenders)
    {
      this_week: this_week,
      next_week: next_week,
      can_still_finish_last: contenders.map { |team| team[:owner] }
    }
  end

  def generate_last_place_watch(week)
    return @league_service.last_place_teams(2) unless @league_service.in_playoffs?(week + 1)

    @league_service.last_place_teams_among(@bracket.last_place_contenders)
  end

  def generate_season_facts(week, next_week_preview)
    next_pairs = (next_week_preview&.fetch(:matchups) || []).filter_map do |matchup|
      ids = matchup[:teams].map { |team| team[:roster_id] }.compact
      ids if ids.size == 2
    end
    SeasonFacts.new(@league_service, @player_service, week).to_h(next_pairs: next_pairs)
  end
end
