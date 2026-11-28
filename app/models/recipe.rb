class Recipe < ApplicationRecord
  has_many :measurements
  has_many :ingredients, through: :measurements
  has_many :instructions
  has_many :cook_sessions

  # "2 cups leek", one per ingredient.
  def ingredient_lines
    measurements.includes(:ingredient).map do |measurement|
      [measurement.measure_value, measurement.measure_unit, measurement.ingredient.name].compact_blank.join(" ")
    end
  end
end
