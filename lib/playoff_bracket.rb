# frozen_string_literal: true

# Turns Sleeper's raw playoff brackets into named games with stakes, so a recap can tell a
# quarterfinal from a consolation game.
#
# Sleeper records the losers bracket inverted: the lower-scoring team is stored as "w" and
# advances toward the last-place game. Results returned here are always the real ones.
class PlayoffBracket
  # `completed_week` is the latest week whose scores can be treated as final. It fills in
  # results Sleeper hasn't written to the bracket yet.
  def initialize(league_service, completed_week:)
    @league_service = league_service
    @completed_week = completed_week
  end

  # nil when there are no playoff games that week
  def week_summary(week)
    games = games_for(week)
    return nil if games.empty?

    { week: week, round: round_for(week), games: games, byes: byes_for(week) }
  end

  def game_for(week, roster_ids)
    games_for(week).find do |game|
      game[:teams].map { |team| team[:roster_id] }.compact.sort == roster_ids.sort
    end
  end

  # Roster ids of the teams that can still finish last
  def last_place_contenders
    final = losers.find { |match| match['p'] == 1 }
    return [] unless final

    result = result_of(final, :losers)
    return [result[:loser]] if result

    finalists = [1, 2].map { |slot| resolve_slot(final, slot, :losers) }
    return finalists if finalists.all?(Integer)

    losers.flat_map { |match| [match['t1'], match['t2']] }.grep(Integer).uniq - safe_from_last
  end

  private

  def winners
    @league_service.winners_bracket
  end

  def losers
    @league_service.losers_bracket
  end

  def matches(bracket)
    bracket == :winners ? winners : losers
  end

  def round_for(week)
    @league_service.playoff_round_for_week(week)
  end

  def week_for(match)
    @league_service.playoff_week_start + match['r'] - 1
  end

  def games_for(week)
    round = round_for(week)
    return [] unless round

    %i[winners losers].flat_map do |bracket|
      matches(bracket).select { |match| match['r'] == round }.map do |match|
        build_game(match, bracket)
      end
    end
  end

  def build_game(match, bracket)
    {
      bracket: bracket == :winners ? 'playoffs' : 'consolation',
      **(bracket == :winners ? winners_stage(match) : losers_stage(match)),
      teams: [1, 2].map { |slot| describe_slot(match, slot, bracket) }
    }
  end

  def winners_stage(match)
    place = match['p']
    if place == 1
      { stage: 'Championship', stakes: 'winner takes the title' }
    elsif place
      { stage: "#{ordinal(place)}-place game", stakes: 'both teams are out of title contention' }
    else
      rounds_left = winners.map { |m| m['r'] }.max - match['r']
      stage = { 1 => 'Semifinal', 2 => 'Quarterfinal' }.fetch(rounds_left, 'Playoff game')
      { stage: stage, stakes: 'loser is out of title contention' }
    end
  end

  def losers_stage(match)
    place = match['p']
    if place == 1
      { stage: 'Last-place game', stakes: 'loser finishes last in the league' }
    elsif place
      finish = ordinal(@league_service.rosters.size - place)
      { stage: 'Consolation game', stakes: "safe from last place, playing for #{finish}" }
    else
      { stage: 'Consolation game',
        stakes: 'already out of the playoffs; loser moves closer to last place' }
    end
  end

  def describe_slot(match, slot, bracket)
    team = resolve_slot(match, slot, bracket)
    return team_info(team) if team.is_a?(Integer)

    { description: team || 'to be decided' }
  end

  # A roster id, or a description such as "winner of A vs. B" while the feeder is undecided
  def resolve_slot(match, slot, bracket)
    return match["t#{slot}"] if match["t#{slot}"].is_a?(Integer)

    source = match["t#{slot}_from"]
    return nil unless source

    key, match_id = source.first
    outcome = real_outcome(key, bracket)
    feeder = matches(bracket).find { |m| m['m'] == match_id }
    result = result_of(feeder, bracket)
    return result[outcome] if result

    names = [1, 2].map { |s| describe_slot(feeder, s, bracket) }
                  .map { |team| team[:owner] || "(#{team[:description]})" }
    "#{outcome} of #{names.join(' vs. ')}"
  end

  def real_outcome(key, bracket)
    won = key == 'w'
    won = !won if bracket == :losers
    won ? :winner : :loser
  end

  # { winner:, loser: } by actual score, or nil if the game hasn't been decided
  def result_of(match, bracket)
    if match['w'] && match['l']
      return { winner: match['w'], loser: match['l'] } if bracket == :winners

      return { winner: match['l'], loser: match['w'] }
    end
    result_from_scores(match, bracket)
  end

  def result_from_scores(match, bracket)
    return nil if week_for(match) > @completed_week

    ids = [1, 2].map { |slot| resolve_slot(match, slot, bracket) }
    return nil unless ids.all?(Integer)

    scores = @league_service.matchups(week_for(match)).to_h { |t| [t['roster_id'], t['points']] }
    low, high = ids.sort_by { |id| scores[id].to_f }
    return nil unless scores[high].to_f > scores[low].to_f

    { winner: high, loser: low }
  end

  def byes_for(week)
    return [] unless round_for(week) == 1

    winners.select { |match| match['r'] == 2 }.flat_map do |match|
      [1, 2].filter_map { |slot| describe_bye(match, slot) unless match["t#{slot}_from"] }
    end
  end

  def describe_bye(match, slot)
    return nil unless match["t#{slot}"].is_a?(Integer)

    opponent = describe_slot(match, 3 - slot, :winners)
    team_info(match["t#{slot}"])
      .merge(next_opponent: opponent[:owner] || opponent[:description])
  end

  def safe_from_last
    losers.reject { |match| match['p'] }.filter_map do |match|
      result_of(match, :losers)&.fetch(:winner)
    end
  end

  def team_info(roster_id)
    owner = @league_service.roster_owner_map[roster_id] || {}
    {
      roster_id: roster_id,
      owner: owner['display_name'] || 'Unknown',
      team_name: owner['team_name'] || 'Unknown'
    }
  end

  def ordinal(number)
    suffix = { 1 => 'st', 2 => 'nd', 3 => 'rd' }.fetch(number % 10, 'th')
    suffix = 'th' if (11..13).cover?(number % 100)
    "#{number}#{suffix}"
  end
end
