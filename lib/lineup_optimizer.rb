# frozen_string_literal: true

# Works out what a manager could legally have started instead. A set of players is legal when
# every one of them can be given a roster slot that accepts their position.
class LineupOptimizer
  FLEX_SLOTS = {
    'FLEX' => %w[RB WR TE],
    'SUPER_FLEX' => %w[QB RB WR TE],
    'REC_FLEX' => %w[WR TE],
    'WRRB_FLEX' => %w[RB WR]
  }.freeze
  NON_STARTING_SLOTS = %w[BN IR TAXI].freeze

  def initialize(roster_positions, player_service)
    @slots = (roster_positions - NON_STARTING_SLOTS).map { |slot| FLEX_SLOTS.fetch(slot, [slot]) }
    @player_service = player_service
  end

  # Highest score the roster could have produced. Adding players from best to worst, keeping
  # each one that still leaves a legal lineup, is optimal for this kind of assignment.
  def best_total(points_by_player)
    ranked = points_by_player.sort_by { |_id, points| -points }
    lineup = ranked.each_with_object([]) do |(id, _points), chosen|
      chosen << id if legal?(chosen + [id])
    end
    lineup.sum { |id| points_by_player[id] }.round(2)
  end

  # The one legal change that gains the most points, or nil if no change would have helped
  def best_swap(starters, points_by_player)
    active = starters.select { |id| points_by_player.key?(id) }
    bench = points_by_player.keys - active
    # An unfilled starting slot can be filled without benching anyone
    outgoing = active.size < @slots.size ? [nil, *active] : active

    helpful_swaps(bench.product(outgoing), points_by_player).find do |swap|
      legal?(active - [swap[:out]] + [swap[:in]])
    end
  end

  private

  # Swaps that would have gained points, best first
  def helpful_swaps(pairs, points_by_player)
    swaps = pairs.map do |incoming, outgoing|
      gain = points_by_player[incoming] - points_by_player.fetch(outgoing, 0.0)
      { in: incoming, out: outgoing, gain: gain.round(2) }
    end
    swaps.select { |swap| swap[:gain].positive? }.sort_by { |swap| -swap[:gain] }
  end

  def legal?(player_ids)
    return false if player_ids.size > @slots.size

    taken = {}
    player_ids.all? { |id| assigned?(id, taken, []) }
  end

  # Standard augmenting-path matching: move earlier players to other slots when that makes room
  def assigned?(player_id, taken, visited)
    @slots.each_index do |slot|
      next if visited.include?(slot) || !accepts?(slot, player_id)

      visited << slot
      if taken[slot].nil? || assigned?(taken[slot], taken, visited)
        taken[slot] = player_id
        return true
      end
    end
    false
  end

  def accepts?(slot, player_id)
    @player_service.player_positions(player_id).any? { |position| @slots[slot].include?(position) }
  end
end
