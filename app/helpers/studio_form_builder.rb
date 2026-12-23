# Form builder for the new layout. Renders the `.field` markup from
# docs/ui.md: a filled tile holding the label and input, then the hint and the
# attribute's first error, wired with aria-invalid and aria-describedby.
#
#   form_with model: @user, builder: StudioFormBuilder do |f|
#     f.field :email, label: "Courriel", as: :email, autocomplete: "email"
#     f.code :signup_code_token, label: "Code d'inscription", length: 8
#     f.select_field :user_id, staff.map { |u| [ u.full_name, u.id ] }, label: "Entraîneur·e"
#     f.segmented :duration, [ [ "1 h", "1.0" ], [ "30 min", "0.5" ] ], label: "Durée"
#     f.switch :present, [ [ "Présent·e", "1" ], [ "Absent·e", "0" ] ], label: "Présence"
#     f.submit "Enregistrer"
#   end
#
# Inside a .form-rows wrapper (Saisir only) the same markup reads as
# settings-style rows; see docs/ui.md « Forms » and application/_form_rows.scss.
class StudioFormBuilder < ActionView::Helpers::FormBuilder
  INPUTS = {
    text: :text_field,
    email: :email_field,
    password: :password_field,
    tel: :telephone_field,
    date: :date_field,
    time: :time_field,
    number: :number_field,
    search: :search_field,
    textarea: :text_area
  }.freeze

  BUTTON_VARIANTS = %i[primary secondary ghost danger].freeze
  FORWARD_VARIANTS = %i[primary secondary].freeze

  # One labelled input. `label_aside` is extra HTML on the label's line (for
  # example the « Mot de passe oublié? » link). `field_class` goes on the
  # wrapper (e.g. "form-grid__wide"). `icon` is an SVG path drawn before the
  # label (LayoutHelper's *_ICON; styled in .form-rows only). `reveal: true`
  # adds the eye button that shows a password. Other options go to the input.
  def field(attribute, label:, as: :text, hint: nil, label_aside: nil, field_class: nil, icon: nil, reveal: false, **input_options)
    method = INPUTS.fetch(as) { raise ArgumentError, "Unknown field type: #{as.inspect}" }
    raise ArgumentError, "reveal is for password fields only" if reveal && as != :password

    error = error_for(attribute)
    input_options = reveal_input_options.deep_merge(input_options) if reveal

    input = public_send(method, attribute, input_options.merge(
      class: [ "field__input", input_options[:class] ].compact.join(" "),
      aria: input_aria(attribute, hint:, error:).merge(input_options.fetch(:aria, {}))
    ))

    @template.tag.div(class: [ field_classes(error), field_class ].compact.join(" ")) do
      @template.safe_join([
        @template.tag.div(
          @template.safe_join([ field_icon(icon), label_row(attribute, label, label_aside), input, (reveal_button(attribute, label) if reveal) ].compact),
          class: [ "field__box", ("field__box--reveal" if reveal) ].compact.join(" "), data: (reveal_data if reveal)
        ),
        hint_tag(attribute, hint),
        error_tag(attribute, error)
      ].compact)
    end
  end

  # A labelled <select> in the same tile as `field`. `choices` is what
  # `options_for_select` takes ([[label, value], …]).
  def select_field(attribute, choices, label:, hint: nil, field_class: nil, include_blank: false, icon: nil, **input_options)
    error = error_for(attribute)

    input = select(attribute, choices, { include_blank: include_blank }, input_options.merge(
      class: [ "field__input", input_options[:class] ].compact.join(" "),
      aria: input_aria(attribute, hint:, error:).merge(input_options.fetch(:aria, {}))
    ))

    @template.tag.div(class: [ field_classes(error), field_class ].compact.join(" ")) do
      @template.safe_join([
        @template.tag.div(@template.safe_join([ field_icon(icon), label(attribute, label, class: "field__label"), input ].compact), class: "field__box"),
        hint_tag(attribute, hint),
        error_tag(attribute, error)
      ].compact)
    end
  end

  # A fixed-length code (the signup code) typed into one cell per character.
  # The cells have no name: code_input_controller.js joins them into the
  # hidden input that submits. On a re-render the cells show the typed value.
  def code(attribute, label:, length:, hint: nil, autofocus: false)
    error = error_for(attribute)
    value = object.public_send(attribute).to_s
    label_id = field_id(attribute, :label)

    cells = Array.new(length) do |index|
      @template.tag.input(
        type: "text", value: value[index], id: (field_id(attribute) if index.zero?),
        class: "code__cell", maxlength: 1, autocomplete: "off", autocapitalize: "characters",
        spellcheck: false, autofocus: (autofocus if index.zero?),
        aria: { label: "Caractère #{index + 1} sur #{length}", invalid: ("true" if error) },
        data: { code_input_target: "cell",
                action: "input->code-input#input keydown->code-input#keydown paste->code-input#paste focus->code-input#select" }
      )
    end

    @template.tag.div(class: field_classes(error), data: { controller: "code-input" }) do
      @template.safe_join([
        label(attribute, label, class: "field__label", id: label_id),
        @template.tag.div(@template.safe_join(cells), class: "code", role: "group",
                          aria: { labelledby: label_id }.merge(input_aria(attribute, hint:, error:).except(:invalid))),
        hidden_field(attribute, data: { code_input_target: "value" }),
        hint_tag(attribute, hint),
        error_tag(attribute, error)
      ].compact)
    end
  end

  # A checkbox with its label to the right; the whole row is clickable.
  def check(attribute, label:, **input_options)
    @template.tag.label(class: "checkbox") do
      @template.safe_join([
        check_box(attribute, input_options.merge(class: "checkbox__input")),
        @template.tag.span(label, class: "checkbox__label")
      ])
    end
  end

  # A bare input filling a grid cell (« Feuille de temps »): no tile, the
  # label read by screen readers only, the error as the input's tooltip (the
  # page shows it in the flash). Other options go to the input.
  def cell(attribute, label:, **input_options)
    error = error_for(attribute)
    text_field(attribute, input_options.merge(
      class: [ "grid-cell", ("grid-cell--invalid" if error), input_options[:class] ].compact.join(" "),
      title: error, autocomplete: "off",
      aria: { label: label, invalid: ("true" if error) }.merge(input_options.fetch(:aria, {}))
    ))
  end

  # Radio buttons styled as a toggle. `choices` is a list of [label, value],
  # or [label, value, html] where html goes on the option's <label>; an option
  # with `hidden: true` is also disabled and never checked (Saisir's « Durée »,
  # swapped by seance_duration_controller.js).
  # A boolean attribute can use "1"/"0" values: the option matching the
  # current value is checked either way.
  def segmented(attribute, choices, label:, icon: nil)
    error = error_for(attribute)
    current = object.public_send(attribute) if object.respond_to?(attribute)
    options = choices.map do |text, value, html|
      hidden = html&.dig(:hidden) || false
      @template.tag.label(class: "segmented__option", **(html || {})) do
        @template.safe_join([
          radio_button(attribute, value, class: "segmented__input", disabled: hidden,
                                         checked: !hidden && segmented_checked?(current, value)),
          @template.tag.span(text, class: "segmented__text")
        ])
      end
    end

    @template.tag.fieldset(class: field_classes(error), aria: { describedby: (error_id(attribute) if error) }) do
      @template.safe_join([
        @template.tag.legend(label, class: "field__label"),
        field_icon(icon),
        @template.tag.div(@template.safe_join(options), class: "segmented"),
        error_tag(attribute, error)
      ].compact)
    end
  end

  # A large two-option sliding switch, for the choice a form can't afford to
  # get wrong (Présent·e / Absent·e). Styled in .form-rows (Saisir). The second option is the exception and
  # takes the Absence colours when chosen. `choices` is [[label, value], …];
  # a label may hold an icon (safe HTML).
  def switch(attribute, choices, label:)
    error = error_for(attribute)
    current = object.public_send(attribute) if object.respond_to?(attribute)
    options = choices.map do |text, value|
      @template.tag.label(class: "switch__option") do
        @template.safe_join([
          radio_button(attribute, value, class: "switch__input", checked: segmented_checked?(current, value)),
          @template.tag.span(text, class: "switch__text")
        ])
      end
    end

    @template.tag.fieldset(class: "#{field_classes(error)} field--switch", aria: { describedby: (error_id(attribute) if error) }) do
      @template.safe_join([
        @template.tag.legend(label, class: "field__label"),
        @template.tag.div(@template.safe_join(options), class: "switch"),
        error_tag(attribute, error)
      ].compact)
    end
  end

  # A submit button. Only one :primary (gold) button per screen.
  def submit(value = nil, variant: :primary, block: false, **options)
    raise ArgumentError, "Unknown button variant: #{variant.inspect}" unless BUTTON_VARIANTS.include?(variant)

    classes = [ "btn", "btn--#{variant}", ("btn--block" if block), options.delete(:class) ].compact.join(" ")
    label = value || submit_default_value
    # Forward actions (save, continue) carry the arrow; ghost and danger don't.
    content = FORWARD_VARIANTS.include?(variant) ? @template.safe_join([ label, @template.button_arrow ]) : label
    button(options.merge(type: "submit", name: nil, class: classes)) { content }
  end

  # Errors on :base, shown above the fields. `also` adds the full messages of
  # attributes the form has no field for (occurred_at behind date and time).
  def base_errors(also: [])
    messages = object.respond_to?(:errors) ? object.errors[:base] + also.flat_map { |attr| object.errors.full_messages_for(attr) } : []
    return if messages.empty?

    @template.tag.div(class: "flash flash--alert", role: "alert") do
      @template.tag.ul(class: "flash__message flash__list") do
        @template.safe_join(messages.map { |message| @template.tag.li(message) })
      end
    end
  end

  private

  def field_icon(path)
    @template.tag.span(@template.icon_svg(path, size: 20), class: "field__icon") if path
  end

  def reveal_data
    { controller: "password-visibility",
      action: "submit@document->password-visibility#hide turbo:before-cache@document->password-visibility#hide" }
  end

  # Once shown, the password is a text input: keep the browser from
  # capitalizing it or sending it to a spellchecker.
  def reveal_input_options
    { autocapitalize: "none", spellcheck: false, data: { password_visibility_target: "input" } }
  end

  # Hidden until password_visibility_controller.js connects. `aria-pressed` carries
  # the state, so the name stays the same; the CSS picks the icon from it.
  def reveal_button(attribute, label)
    @template.tag.button(
      @template.safe_join([ @template.icon_svg(LayoutHelper::EYE_ICON, size: 20), @template.icon_svg(LayoutHelper::EYE_OFF_ICON, size: 20) ]),
      type: "button", class: "field__reveal", hidden: true,
      aria: { label: "Afficher « #{label} »", pressed: "false", controls: field_id(attribute) },
      data: { password_visibility_target: "button", action: "password-visibility#toggle" }
    )
  end

  def segmented_checked?(current, value)
    return false if current.nil?
    return ActiveModel::Type::Boolean.new.cast(value.to_s) == current if current == true || current == false

    current.to_s == value.to_s
  end

  def error_for(attribute)
    return unless object.respond_to?(:errors)

    object.errors[attribute].first
  end

  def field_classes(error)
    [ "field", ("field--invalid" if error) ].compact.join(" ")
  end

  def label_row(attribute, text, aside)
    label_tag = label(attribute, text, class: "field__label")
    return label_tag unless aside

    @template.tag.div(@template.safe_join([ label_tag, aside ]), class: "field__label-row")
  end

  def input_aria(attribute, hint:, error:)
    described_by = [ (hint_id(attribute) if hint), (error_id(attribute) if error) ].compact
    aria = {}
    aria[:invalid] = "true" if error
    aria[:describedby] = described_by.join(" ") if described_by.any?
    aria
  end

  def hint_tag(attribute, hint)
    @template.tag.p(hint, class: "field__hint", id: hint_id(attribute)) if hint
  end

  def error_tag(attribute, error)
    @template.tag.p(error, class: "field__error", id: error_id(attribute)) if error
  end

  def hint_id(attribute)
    field_id(attribute, :hint)
  end

  def error_id(attribute)
    field_id(attribute, :error)
  end
end
