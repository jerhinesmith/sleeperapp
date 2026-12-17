# frozen_string_literal: true

require 'spec_helper'

RSpec.describe FamilyAngles do
  let(:angles) do
    described_class.new(
      [{ 'type' => 'mother_son', 'members' => %w[Mom Son] },
       { 'type' => 'partners', 'members' => %w[Son Partner] },
       { 'type' => 'cousins', 'members' => %w[Son CousinA CousinB] }]
    )
  end

  it 'describes a direct relationship the same way whoever is listed first' do
    expect(angles.between('son', 'mom')).to eq(["Mom is Son's mother - Son is Mom's son"])
    expect(angles.between('Mom', 'Son')).to eq(angles.between('Son', 'Mom'))
  end

  it 'names only the two opponents from a larger group' do
    expect(angles.between('CousinB', 'Son')).to eq(['Son, CousinB are cousins'])
  end

  it 'finds a link through a partner' do
    expect(angles.between('Mom', 'Partner'))
      .to eq(["Son and Partner are partners, and Mom is Son's mother - Son is Mom's son"])
  end

  it 'returns nothing for unrelated opponents' do
    expect(angles.between('Mom', 'Stranger')).to eq([])
  end
end
