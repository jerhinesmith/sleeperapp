# frozen_string_literal: true

require 'yaml'

# Remembers which Madison Beer quote each week's recap used, so they don't repeat
class QuoteHistory
  DEFAULT_PATH = File.join(__dir__, '..', 'config', 'quote_history.yml')
  HEADER = <<~TEXT
    # Madison Beer quotes already used, by season and week.
    #
    # bin/generate_llm_prompt adds each week's pick here and avoids repeating one until every
    # quote has been used. Re-running a week keeps its quote; delete the line to get a new one.
  TEXT

  def initialize(path = DEFAULT_PATH)
    @path = path
    @seasons = File.exist?(path) ? (YAML.load_file(path) || {}) : {}
  end

  def quote_for(season, week)
    (@seasons[season.to_i] || {})[week.to_i]
  end

  # This season's quotes from other weeks, oldest first. Repeats appear once, at their last use.
  def used_in(season, except_week: nil)
    weeks = (@seasons[season.to_i] || {}).reject { |week, _text| week == except_week.to_i }
    weeks.sort.map(&:last).reverse.uniq.reverse
  end

  def record(season, week, text)
    return if quote_for(season, week) == text

    (@seasons[season.to_i] ||= {})[week.to_i] = text
    sorted = @seasons.sort.to_h.transform_values { |weeks| weeks.sort.to_h }
    File.write(@path, HEADER + YAML.dump(sorted))
  end
end
