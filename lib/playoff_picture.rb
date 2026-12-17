# frozen_string_literal: true

# Describes how the last week of the regular season settled the playoff field, and which
# single lineup choices would have changed it. Ties are broken by total points.
class PlayoffPicture
  Team = Struct.new(:id, :wins, :points, keyword_init: true)

  # `games` are the season's SeasonFacts::Game results. `decisive_swaps` maps the roster id of a
  # losing team to the lineup change that would have won its game this week.
  def initialize(games:, playoff_teams:, names:, decisive_swaps: {})
    @games = games
    @playoff_teams = playoff_teams
    @names = names
    @decisive_swaps = decisive_swaps
    @week = games.map(&:week).max
  end

  def lines
    ["Made the playoffs, in seed order (ties are broken by total points): #{list(field)}",
     *one_win_short,
     *@decisive_swaps.filter_map { |id, swap| describe_swing(id, swap) }]
  end

  private

  def teams
    @teams ||= @names.keys.map do |id|
      scores = @games.flat_map(&:scores).select { |roster_id, _points| roster_id == id }
      Team.new(id: id, wins: @games.count { |game| game.winner == id && !game.tie? },
               points: scores.sum { |_id, points| points }.round(2))
    end
  end

  def field(entries = teams)
    entries.sort_by { |team| [-team.wins, -team.points] }.first(@playoff_teams).map(&:id)
  end

  def one_win_short
    (teams.map(&:id) - field).filter_map do |id|
      next unless field(adjust(id => { wins: 1 })).include?(id)

      "#{name(id)} missed the playoffs by one win"
    end
  end

  def describe_swing(id, swap)
    game = @games.find { |g| g.week == @week && g.loser == id }
    changed = field(adjust(id => { wins: 1, points: swap[:gain] }, game.winner => { wins: -1 }))
    joined = changed - field
    return nil if joined.empty?

    "If #{name(id)} had started #{swap[:description]}, #{name(id)} would have beaten " \
      "#{name(game.winner)}, and #{list(joined)} would have made the playoffs instead of " \
      "#{list(field - changed)}"
  end

  def adjust(changes)
    teams.map do |team|
      change = changes.fetch(team.id, {})
      Team.new(id: team.id, wins: team.wins + change.fetch(:wins, 0),
               points: team.points + change.fetch(:points, 0))
    end
  end

  def list(ids)
    ids.map { |id| name(id) }.join(', ')
  end

  def name(id)
    @names[id]
  end
end
