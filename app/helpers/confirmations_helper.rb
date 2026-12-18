module ConfirmationsHelper
  # The count by a trainer's name on Confirmations: rows left, a semi-privé
  # group counting once (ConfirmationList.left_for).
  def confirmations_count(count)
    "#{count} à confirmer"
  end

  # The checkbox and row id of a semi-privé group on Confirmations.
  def semi_prive_group_item_id(group)
    "semi_prive_group_#{group.first.semi_prive_group_id}_item"
  end
end
