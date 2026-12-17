# frozen_string_literal: true

require_relative 'lineup_optimizer'
require_relative 'playoff_picture'

# Calculates season-wide facts through a given week (rankings, records, streaks, earlier
# meetings, legal lineup changes) so the LLM can quote them instead of guessing.
class SeasonFacts # rubocop:disable Metrics/ClassLength
  Game = Struct.new(:week, :winner, :loser, :winner_points, :loser_points, keyword_init: true) do
    def margin
      (winner_points - loser_points).round(2)
    end

    def tie?
      winner_points == loser_points
    end

    def rosters
      [winner, loser].sort
    end

    def scores
      [[winner, winner_points], [loser, loser_points]]
    end
  end

  RECORD_COUNT = 3

  def initialize(league_service, player_service, week)
    @league_service = league_service
    @player_service = player_service
    @week = week
  end

  # `next_pairs` is a list of [roster_id, roster_id] for next week's known matchups
  def to_h(next_pairs: [])
    {
      through_week: @week,
      this_week: this_week_games.map { |game| describe_game(game) },
      this_week_scores: ranked_week_scores,
      season_records: season_records,
      streaks: streaks,
      next_week_history: next_pairs.map { |pair| describe_history(pair, through: @week) },
      lineup_decisions: lineups.map { |lineup| describe_lineup(lineup) },
      playoff_picture: playoff_picture
    }.compact
  end

  private

  def games
    @games ||= (1..@week).flat_map { |week| games_in(week) }
  end

  def games_in(week)
    by_matchup = @league_service.matchups(week).group_by { |team| team['matchup_id'] }
    by_matchup.filter_map do |matchup_id, teams|
      next if matchup_id.nil? || teams.size != 2
      next if teams.all? { |team| team['points'].to_f.zero? }

      low, high = teams.sort_by { |team| team['points'].to_f }
      Game.new(week: week, winner: high['roster_id'], loser: low['roster_id'],
               winner_points: high['points'].to_f, loser_points: low['points'].to_f)
    end
  end

  def this_week_games
    games.select { |game| game.week == @week }
  end

  def describe_game(game)
    return "#{score_line(game)}. A tie." if game.tie?

    "#{score_line(game)}, margin #{format_points(game.margin)} (#{margin_rank(game)}). " \
      "#{describe_history(game.rosters, through: @week - 1)}"
  end

  def margin_rank(game)
    bigger = games.count { |other| other.margin > game.margin } + 1
    closer = games.count { |other| other.margin < game.margin } + 1
    rank, label = bigger <= closer ? [bigger, 'biggest'] : [closer, 'closest']
    "##{rank} #{label} margin of #{games.size} games this season"
  end

  def describe_history(rosters, through:)
    names = rosters.map { |id| name(id) }.join(' and ')
    past = games.select { |game| game.week <= through && game.rosters == rosters.sort }
    return "#{names} have not met before this season." if past.empty?

    "Earlier meetings between #{names}: " \
      "#{past.map { |game| "Week #{game.week}, #{score_line(game)}" }.join('; ')}."
  end

  def all_scores
    @all_scores ||= games.flat_map { |g| g.scores.map { |id, points| [points, id, g.week] } }
                         .sort_by { |points, _id, _week| -points }
  end

  def ranked_week_scores
    all_scores.each_with_index.select { |(_points, _id, week), _index| week == @week }
              .map do |(points, id, _week), index|
      "#{name(id)} #{format_points(points)} (##{index + 1} of #{all_scores.size} this season)"
    end
  end

  def season_records
    by_margin = games.reject(&:tie?).sort_by(&:margin)
    {
      biggest_margins: by_margin.last(RECORD_COUNT).reverse.map { |g| describe_record(g) },
      closest_games: by_margin.first(RECORD_COUNT).map { |g| describe_record(g) },
      highest_scores: all_scores.first(RECORD_COUNT).map { |score| describe_score(score) },
      lowest_scores: all_scores.last(RECORD_COUNT).reverse.map { |score| describe_score(score) }
    }
  end

  def describe_record(game)
    "Week #{game.week}: #{score_line(game)} (by #{format_points(game.margin)})"
  end

  def describe_score(score)
    points, id, week = score
    "#{name(id)} #{format_points(points)} (Week #{week})"
  end

  def streaks
    @league_service.roster_owner_map.keys.filter_map do |id|
      results = games.select { |game| game.rosters.include?(id) }.sort_by { |game| -game.week }
                     .map { |game| result_for(game, id) }
      length = results.take_while { |result| result == results.first }.size
      next if length < 2 || results.first == :tied

      "#{name(id)} has #{results.first} #{length} straight"
    end
  end

  def result_for(game, roster_id)
    return :tied if game.tie?

    game.winner == roster_id ? :won : :lost
  end

  # What each of this week's teams scored, and the best they could have done
  def lineups
    @lineups ||= begin
      optimizer = LineupOptimizer.new(@league_service.roster_positions, @player_service)
      teams = @league_service.matchups(@week).to_h { |team| [team['roster_id'], team] }

      this_week_games.flat_map do |game|
        game.scores.map { |id, _points| analyze_lineup(teams[id], game, optimizer) }
      end
    end
  end

  def analyze_lineup(team, game, optimizer)
    points = team['players_points'].transform_values(&:to_f)
    swap = optimizer.best_swap(team['starters'], points)
    {
      id: team['roster_id'],
      game: game,
      actual: team['points'].to_f,
      best: optimizer.best_total(points),
      swap: swap&.merge(description: describe_swap(swap, points))
    }
  end

  def describe_lineup(lineup)
    team = name(lineup[:id])
    swap, best, game = lineup.values_at(:swap, :best, :game)
    return "#{team} started the best possible lineup." if swap.nil? && best <= lineup[:actual]

    line = "#{team} scored #{format_points(lineup[:actual])}; best legal lineup was " \
           "#{format_points(best)}."
    line += " Best single change: #{swap[:description]}, +#{format_points(swap[:gain])}." if swap
    line += " #{lineup_verdict(game, swap, best)}" if game.loser == lineup[:id] && !game.tie?
    line
  end

  def describe_swap(swap, points)
    incoming = "#{player(swap[:in])} (#{format_points(points[swap[:in]])})"
    return "#{incoming} in an empty slot" unless swap[:out]

    "#{incoming} over #{player(swap[:out])} (#{format_points(points[swap[:out]])})"
  end

  # Only for the last week of the regular season, when the playoff field is settled
  def playoff_picture
    return nil unless @week + 1 == @league_service.playoff_week_start && games.any?

    PlayoffPicture.new(
      games: games, playoff_teams: @league_service.playoff_team_count,
      names: @league_service.roster_owner_map.transform_values { |owner| owner['display_name'] },
      decisive_swaps: decisive_swaps
    ).lines
  end

  # Losing teams that one lineup change would have turned into winners
  def decisive_swaps
    decisive = lineups.select do |lineup|
      game, swap = lineup.values_at(:game, :swap)
      game.loser == lineup[:id] && swap && swap[:gain] > game.margin
    end
    decisive.to_h { |lineup| [lineup[:id], lineup[:swap]] }
  end

  def lineup_verdict(game, swap, best)
    if swap && swap[:gain] > game.margin
      "That one change would have won the game by #{format_points(swap[:gain] - game.margin)}."
    elsif best > game.winner_points
      'No single change would have won it, but the best legal lineup would have.'
    else
      'Even the best legal lineup would have lost.'
    end
  end

  def player(id)
    "#{@player_service.player_name(id)}, #{@player_service.player_positions(id).join('/')}"
  end

  def score_line(game)
    verb = game.tie? ? 'tied' : 'beat'
    "#{name(game.winner)} #{verb} #{name(game.loser)} " \
      "#{format_points(game.winner_points)}-#{format_points(game.loser_points)}"
  end

  def name(roster_id)
    @league_service.roster_owner_map.dig(roster_id, 'display_name') || 'Unknown'
  end

  def format_points(points)
    format('%.2f', points)
  end
end
