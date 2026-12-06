# Labels and drawings for the dashboard (dashboards/show). See ServiceWatch
# for what each flag means.
module DashboardsHelper
  FLAG_LABELS = {
    ended: "Terminé, encore actif",
    ending: "Se termine bientôt",
    behind: "En retard",
    quiet: "Sans séance récente",
    low: "Presque épuisé",
    used_up: "Séances épuisées"
  }.freeze

  FLAG_TONES = {
    ended: "danger", ending: "planned", behind: "warning",
    quiet: "neutral", low: "warning", used_up: "danger"
  }.freeze

  # The count tiles, in order: nil is « every active service ».
  TILES = {
    nil => [ "Services actifs", "all" ],
    "termines" => [ "Terminés encore actifs", "danger" ],
    "retard" => [ "En retard", "warning" ],
    "fin" => [ "Se terminent d'ici 30 j", "planned" ],
    "silence" => [ "Sans séance depuis 14 j", "neutral" ],
    "epuises" => [ "Presque épuisés", "warning" ]
  }.freeze

  def watch_flag(flag)
    tag.span(FLAG_LABELS.fetch(flag), class: "flag flag--#{FLAG_TONES.fetch(flag)}")
  end

  # Séances used as a bar, coloured by ProgressHelper's rule, with a gold
  # tick at the time elapsed. Sized by the SVG's own attributes.
  def pace_bar(line)
    used = line.used_percent.to_i.clamp(0, 100)
    time = line.time_percent.to_i.clamp(0, 100)
    tone = progress_usage_color(used, time).delete_prefix("bg-")
    tag.svg(class: "pace", viewBox: "0 0 100 12", preserveAspectRatio: "none", role: "img",
            aria: { label: "Séances utilisées #{used} %, temps écoulé #{time} %" }) do
      safe_join([
        tag.rect(x: 0, y: 3, width: 100, height: 6, rx: 3, class: "pace__track"),
        tag.rect(x: 0, y: 3, width: used, height: 6, rx: 3, class: "pace__used pace__used--#{tone}"),
        tag.rect(x: (time - 0.75).clamp(0, 98.5), y: 0, width: 1.5, height: 12, class: "pace__time")
      ])
    end
  end

  # A staff member's services as one stacked bar: behind, ending, quiet, on
  # time (ServiceWatch#health_of). Sized by the SVG's own attributes.
  def health_bar(health)
    total = health.values.sum
    return tag.span("Aucun service actif", class: "text-muted text-small") if total.zero?

    x = 0.0
    rects = health.filter_map do |part, n|
      next if n.zero?

      width = (n * 100.0 / total).round(2)
      rect = tag.rect(x: x.round(2), y: 0, width: width, height: 8, class: "health__#{part}")
      x += width
      rect
    end
    tag.svg(safe_join(rects), class: "health", viewBox: "0 0 100 8", preserveAspectRatio: "none", role: "img",
                              aria: { label: "#{health[:behind]} en retard, #{health[:ending]} se terminent, " \
                                             "#{health[:quiet]} sans séance, #{health[:ok]} à l'heure" })
  end

  # « fin 12/12/2026 · dans 6 j », « fin 01/12/2026 · il y a 5 j ».
  def watch_end_label(line, today = Date.current)
    date = line.service.expire_date
    return "fin inconnue" unless date

    days = (date - today).to_i
    when_label = if days.positive? then "dans #{days} j"
    elsif days.zero? then "aujourd'hui"
    else "il y a #{-days} j"
    end
    "fin #{l(date)} · #{when_label}"
  end

  # « +4 vs 4 sem. préc. », « −3 vs 4 sem. préc. », « = 4 sem. préc. ».
  def activity_delta(now, before)
    diff = now - before
    return tag.span("= 4 sem. préc.", class: "delta") if diff.zero?

    tag.span("#{diff.positive? ? '+' : '−'}#{diff.abs} vs 4 sem. préc.",
             class: "delta delta--#{diff.positive? ? 'up' : 'down'}")
  end
end
