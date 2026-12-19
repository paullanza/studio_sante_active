# PROTOTYPE (ENG-243, throwaway branch paullanza/243-timesheet-prototype):
# what the « Feuille de temps » and « Feuilles de temps » layout variants
# share.
module TimesheetsPrototypeHelper
  PROTO_SHOW_VARIANTS = {
    "actuelle" => "Actuelle",
    "A" => "Grille + panneau du jour",
    "B" => "Transposée : catégories × jours",
    "C" => "Journal par jour"
  }.freeze

  PROTO_INDEX_VARIANTS = {
    "actuelle" => "Actuelle",
    "A" => "Liste dense + barres",
    "B" => "Revue : liste + aperçu",
    "C" => "Cartes",
    "D" => "Liste + catégories par semaine"
  }.freeze

  # Each pay category with its columns and their full names, for the variants
  # that list columns as rows: [category key, label, [[column, name], ...]].
  PROTO_ROWS = [
    [ :admin, "Admin", [ [ :admin, "Admin" ] ] ],
    [ :ceg, "CEG", [ [ :ceg, "CEG" ] ] ],
    [ :comptoir, "Comptoir", [ [ :comptoir, "Comptoir" ] ] ],
    [ :entrainement_prive, "Ent. privé", [ [ :dossiers, "Dossiers" ], [ :prive_present, "Présent" ], [ :prive_absent, "Absent (-24h)" ] ] ],
    [ :semi_prive, "Semi-privé", [ [ :semi_present, "Présent" ], [ :semi_absent, "Absent (-24h)" ] ] ],
    [ :services_speciaux, "Serv. spéciaux", [ [ :speciaux_present, "Présent" ], [ :speciaux_absent, "Absent (-24h)" ] ] ]
  ].freeze

  # The real hours corrections (ENG-228, « Ajustements »), by column.
  def proto_corrections_by_column(timesheet)
    hours = timesheet.corrections_hours
    Timesheet::COLUMNS.to_h { |c| [ c, hours[c] ] }.reject { |_c, h| h.zero? }
  end

  def proto_category_of(column)
    Timesheet::PAY_CATEGORIES.find { |_key, columns| columns.include?(column) }&.first
  end

  def proto_signed_hours(hours)
    (hours.positive? ? "+" : "−") + timesheet_decimal_hours(hours.abs)
  end

  # One line of a day (séance, semi-privé group or consultation), flattened
  # so each variant lays it out its own way.
  def proto_item(item, admin)
    case item
    when Timesheet::Group
      { time: l(item.occurred_at, format: "%H:%M"), kind: "Semi-privé", duration: item.duration_short,
        who: safe_join(item.sessions.map { |s| link_to(s.fliip_user.full_name, fliip_service_path(s.fliip_service)) }, ", "),
        short_who: item.sessions.map { |s| s.fliip_user.user_firstname }.join(", "),
        outcome: outcome_badge_class(item.first), outcome_label: item.outcomes.map(&:outcome_label).uniq.join(" / "),
        count: item.sessions.size }
    when Session
      { time: l(item.occurred_at, format: "%H:%M"), kind: timesheet_item_category(item, show_to_define: admin[:category_to_define]),
        duration: item.duration_short,
        who: link_to(item.fliip_user.full_name, fliip_service_path(item.fliip_service), title: item.fliip_service.service_name),
        short_who: "#{item.fliip_user.user_firstname} #{item.fliip_user.user_lastname.to_s[0]}.",
        outcome: outcome_badge_class(item), outcome_label: item.outcome_label, count: 1 }
    else
      absent = item.present == false
      { time: l(item.occurred_at, format: "%H:%M"), kind: "Consultation", duration: "1 h",
        who: "#{item.first_name} #{item.last_name}", short_who: "#{item.first_name} #{item.last_name.to_s[0]}.",
        outcome: absent ? "badge--absence" : "badge--chargee", outcome_label: absent ? "Absent·e" : "Présent·e", count: 1 }
    end
  end

  # « Privé 4 · Semi 2 · Admin 1 »: a day's non-zero categories, short.
  def proto_day_mix(hours)
    short = { admin: "Admin", ceg: "CEG", comptoir: "Comptoir", entrainement_prive: "Privé", semi_prive: "Semi", services_speciaux: "Spéc." }
    hours.by_category.reject { |_k, v| v.zero? }.map { |k, v| "#{short.fetch(k)} #{timesheet_decimal_hours(v)}" }.join(" · ")
  end

  # The share of each category in a total, for the stacked bars.
  def proto_bar(by_category)
    total = by_category.values.select(&:positive?).sum
    return [] if total.zero?

    by_category.select { |_k, v| v.positive? }.map { |k, v| [ k, (v / total * 100).round(1), v ] }
  end
end
