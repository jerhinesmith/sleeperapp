# frozen_string_literal: true

require_relative 'config_loader'

# Finds how two opponents are related, directly or through a spouse or partner
class FamilyAngles
  COUPLE_TYPES = %w[spouses partners].freeze

  def initialize(relationships = ConfigLoader.load_relationships)
    @relationships = relationships
  end

  def between(owner, opponent)
    direct = describe_links(owner, opponent)
    return direct if direct.any?

    through_partner(owner, opponent) + through_partner(opponent, owner)
  end

  private

  def through_partner(owner, opponent)
    partners_of(owner).flat_map do |partner, couple|
      next [] if same?(partner, opponent)

      describe_links(partner, opponent).map do |link|
        "#{describe(couple, owner, partner)}, and #{link}"
      end
    end
  end

  def partners_of(owner)
    couples = @relationships.select do |link|
      COUPLE_TYPES.include?(link['type']) && member?(link, owner)
    end
    couples.map { |couple| [couple['members'].find { |name| !same?(name, owner) }, couple] }
  end

  def describe_links(owner, other)
    links = @relationships.select { |link| member?(link, owner) && member?(link, other) }
    links.map { |link| describe(link, owner, other) }
  end

  # Keeps the order from the config, because "mother_son" depends on who is listed first
  def describe(link, *people)
    members = link['members'].select { |name| people.any? { |person| same?(person, name) } }
    ConfigLoader.build_relationship_description(link, members)
  end

  def member?(link, person)
    link['members'].any? { |name| same?(name, person) }
  end

  def same?(name, other)
    name.to_s.casecmp?(other.to_s)
  end
end
