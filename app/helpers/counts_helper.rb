# Séance and absence counts are floats (a 30 min séance counts as half).
# Shown French style, without a trailing « ,0 »: 1.0 → « 1 », 1.5 → « 1,5 ».
module CountsHelper
  def format_count(value)
    number_with_precision(value.to_f, precision: 2, strip_insignificant_zeros: true, separator: ",", delimiter: " ")
  end

  # A count as a number input's value: « 12 », « 1.5 » (a dot, as the input
  # expects). A value that isn't a number (a refused entry shown again) is
  # left as typed.
  def count_input_value(value)
    return value unless value.is_a?(Numeric)

    value % 1 == 0 ? value.to_i : value
  end
end
