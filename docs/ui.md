# UI reference

How to build a page. Every Total Restructure issue builds from this file; `docs/agents/rebuild.md` has the rules for shipping a page. The approved mockups are in `docs/design/`.

## Rules

- Dark and light (the device setting, or the « Plus » menu switch), mobile first: build for 375 px, then check 768 px and desktop, and check both modes.
- One gold button (`.btn--primary`) per screen: the page's main action.
- No Bootstrap classes, no `simple_form`, no inline styles and no raw hex in views or component styles. Colours come from the tokens below.
- Lists are cards on mobile. Admin lists (Confirmations, Personnel, Allocations) become tables from 768 px.
- Touch targets are at least 44 px. Buttons, the gold button and one-line fields are 44 px (`--control-height`); a field tile with its label is 50 px. Inputs stay at 16 px text, since iOS zooms in on anything smaller.
- UI copy is French. Dates show as `dd/mm/yyyy`, times as `HH:MM` (`l(date)` gives `dd/mm/yyyy`).
- Icons are inline SVG (`icon_svg`), never an icon font.
- Never show a status with colour alone: badges always carry their label.

## Files

| What | Where |
| -- | -- |
| Layout | `app/views/layouts/application.html.erb` |
| Top nav | `app/views/layouts/_nav.html.erb` |
| Flash | `app/views/shared/_flash.html.erb`, `flash_controller.js` |
| Helpers | `app/helpers/layout_helper.rb` |
| Form builder | `app/helpers/studio_form_builder.rb` |
| Styles | `app/assets/stylesheets/application.scss`, partials in `application/` (each listed with `@use` in `application.scss`) |
| JS entry | `app/javascript/application.js` (Turbo and the Stimulus controllers) |
| Fonts | `app/assets/fonts/` (Barlow 500/600/700, Lato 400/700, OFL licence in `OFL.txt`) |

`bin/dev` compiles `application.scss` into `app/assets/builds/application.css` and recompiles it on change.

## A page on the layout

Every page, Devise's included, uses `layouts/application`; a controller declares nothing. In the view, declare the nav section, the page title, and a back link instead of a header band:

```erb
<% content_for :nav_section, "clients" %>
<% content_for :title, "Ysolde Brisebois" %>

<%= back_link_to "Clients", fliip_users_path %>
```

Nav sections: `dashboard`, `clients`, `saisir`, `mes_services`, `feuille_de_temps`, `plus` (every page reached from the « Plus » menu). The browser tab reads « Ysolde Brisebois · GEKO ». The page sits in `<main class="page">`: a 16 px gutter on mobile and a 960 px column from tablet up. A list with many columns declares `content_for :page_wide, true` to use the screen's width (up to 1680 px). Signed-out forms use `auth-split` (see Forms); other short signed-out pages (« Mot de passe oublié ») use `<div class="page-narrow auth">`. Pages don't repeat the app's name: the brand bar carries it.

## Brand and full-screen web app

The app is called GEKO. Every page starts with the brand bar: « GEKO » in Barlow 700, gold (`--accent-text`), then « par Studio Santé Active » in Lato, light green (`--brand-light`). The brand name is the one gold item besides the page's main action. It links to the user's landing page (`home_path`), or to sign in when signed out. Signed in, the staff member's name (`.signed-in-as`, muted, cut with « … » when long) sits at the right of the brand bar on a phone, and in the masthead's right column from 1024 px.

GEKO can be added to a phone's home screen and opens full screen:

- `public/manifest.json`: name, `display: standalone`, colours, icons. The icons (`public/icon-192.png`, `icon-512.png`, `apple-touch-icon.png`, `favicon.ico`) are placeholders, a gold « G » on the brand green, until there is a logo.
- The layout's `<head>` has the theme colour and the Apple web app tags, with a translucent status bar and `viewport-fit=cover`.
- Content stays clear of the notch and home indicator through the safe-area variables in `application/_layout.scss`: `--safe-top`, `--safe-right`, `--safe-bottom`, `--safe-left`, and the gutters `--gutter-left` / `--gutter-right`. Anything fixed or sticky to a screen edge must add the matching inset (the nav sticks at `top: var(--safe-top)`).
- An installed app has no browser back button: every page needs a way back (the nav, or `back_link_to`).

## Top nav

Five tabs on every width, icon above label: Dashboard, Clients, Saisir, Mes services, Plus. Where `policy(Timesheet).mine?` allows it, « Feuille de temps » takes « Mes services »'s tab and « Mes services » moves to the top of the « Plus » menu (« Plus » is then active on that page). Its label is the one that wraps to two lines on a phone (`nav_tab_to …, wrap: true`); tabs are top-aligned so the icons stay level. On a phone the brand bar sits above the tabs and only the tabs stick to the top. From 1024 px the brand bar and the tabs share one sticky bar (`.masthead` in the layout): brand on the left, tabs centred on the page. `nav_tab_to(label, path, section)` renders a tab and marks it active (gold, underlined, `aria-current="page"`) when the page declared that section. « Plus » is a `<details>` menu with no JS. Each item is gated by its policy in the partial: add a page by adding a link inside `if policy(...).action?`, never a role check.

## Tokens

CSS custom properties on `:root` (`application/_tokens.scss`). Use `var(--name)`. Dark is the default. The page is light when the « Mode clair » switch in the « Plus » menu is on (`ThemesController` saves it in a `theme` cookie for that device, and the layout writes `<html data-theme="light">`), or when the device is set to light and the switch hasn't been set to « Mode sombre ». The light values at the end of `_tokens.scss` then replace the dark ones, so components rarely need their own light rules. A colour that differs between modes is a token. When a rule truly differs (a filter, a visibility), wrap it in `@include theme.when-light { … }` from `application/_theme.scss` (`@use "theme";`), never in a bare `prefers-color-scheme` media query, which would ignore the switch. Text pairs in both modes meet WCAG AA (4.5:1).

| Token | Dark | Light | Use |
| -- | -- | -- | -- |
| `--bg` | #0E1411 | #E6EBE6 | page, input background |
| `--surface` | #16201A | #FFFFFF | cards, nav, menus |
| `--surface-2` | #1E2B23 | #DCE4DE | stat tiles, secondary buttons, hovers |
| `--border` | #2C3B31 | #9AAB9F | separators, input borders |
| `--border-strong` | #3E7A55 | #2F6B47 | top card, focused input, secondary button |
| `--status-bar` | `--surface` | `--brand` | behind the installed app's status bar, whose text is always white |
| `--shadow-menu`, `--backdrop` | black 45 %, 60 % | green-black 22 %, 50 % | the « Plus » menu's shadow, a dialog's backdrop |
| `--brand` | #2F6B47 | #2F6B47 | checked segmented option |
| `--on-brand` | #FFFFFF | #FFFFFF | text on brand |
| `--brand-light` | #6FBF8E | #1F5A37 | links, section labels |
| `--accent` | #D4A537 | #D4A537 | gold fills with `--on-accent` text: the main action, a checked pill |
| `--accent-text` | #D4A537 | #6E4D05 | gold text, lines and focus rings: active tab, field labels, the brand name |
| `--accent-hover` | #E6BE5C | #E6BE5C | gold hover |
| `--accent-shadow` | #8C6B1F | #8C6B1F | the gold button's hard shadow |
| `--on-accent` | #14110A | #14110A | text on gold |
| `--text` | #ECEFEA | #0B130E | text |
| `--text-muted` | #A3B0A7 | #3F4C43 | secondary text |
| `--danger` | #F08A8A | #9A1C15 | errors, destructive text |
| `--danger-border` | #8C3A3A | #D98C86 | danger button border, alert border |
| `--field-invalid-border` | #C65B5B | #A8281F | invalid input border |
| `--badge-chargee-bg` / `-fg` | #1F3A2A / #8FD6A9 | #CFE9D7 / #155A30 | Présent·e |
| `--badge-absence-bg` / `-fg` | #36341A / #F2EC62 | #F2EA8E / #5A5100 | Absence (yellow), wherever an outcome shows |
| `--badge-moins24-bg` / `-fg` | #451616 / #FF6259 | #F9D3D0 / #9A1C15 | -24h (red), wherever an outcome shows |
| `--badge-planned-bg` / `-fg` | #2A2E3D / #A9B8F0 | #D6DEF6 / #283B8F | Planifié |
| `--badge-warning-bg` / `-fg` | #3D2E1A / #F2B66D | #F7DDBB / #7A4505 | Suspendu, overrun, Mode correction |
| `--badge-unconfirmed-bg` / `-fg` | #33301A / #E6CC6A | #EDE1B6 / #5E4E12 | Non confirmée |
| `--badge-retire-bg` / `-fg` | #3A1F22 / #F08A8A | #F4D2D6 / #8A2029 | Retiré de Fliip |
| `--cat-admin`, `--cat-ceg`, `--cat-comptoir`, `--cat-entrainement-prive`, `--cat-semi-prive`, `--cat-services-speciaux` | `--badge-planned-fg`, `--accent-text`, `--text-muted`, `--brand-light`, `--badge-warning-fg`, `--badge-moins24-fg` | same tokens, so they follow light mode | timesheet pay categories: a card's top rule, a column's underline |
| `--progress-*` | #0D6EFD, #6C757D, #FFC107, #FD7E14, #DC3545 | same; track #CDD6CF | progress bars (unchanged) |

Type: `--font-heading` (Barlow) for headings and buttons, `--font-body` (Lato) for everything else. Sizes: page title 26, section 20, card title 16, label 12 uppercase (`.eyebrow`), body 15, secondary 13, inputs 16. Only these fonts and weights exist: Barlow 500, 600, 700 and Lato 400, 700. Never set another family (use the two tokens) or another weight: a Lato 600 or a Barlow 400 is faked by the browser.

## Séance outcomes

An Absence or a -24h costs the client, so it must stand out and never be saved by accident.

- Every outcome shows in its own colour, everywhere it appears (badges, the presence switch, alerts, card stripes): Absence yellow (`--badge-absence-*`), -24h red (`--badge-moins24-*`), Présent·e green (`--badge-chargee-*`, the `chargee` outcome in code). Use these tokens, never one-off colours.
- Presence always defaults to Présent·e, on séances and consultations alike. Never default a presence control to absent.
- Saving an absent séance asks for a second confirmation in a dialog before it submits (see Confirm dialog). Every flow that creates or edits a séance keeps it.

## Components

### Buttons

```erb
<%= link_to new_seance_path, class: "btn btn--primary" do %>
  <%= safe_join([ "Saisir une séance", button_arrow ]) %>
<% end %>
<%= link_to edit_user_path(@user), class: "btn btn--secondary" do %>
  <%= safe_join([ "Modifier", button_arrow ]) %>
<% end %>
<button type="button" class="btn btn--ghost">Annuler</button>
<%= button_to "Supprimer", session_path(s), method: :delete, class: "btn btn--danger",
      form: { data: { turbo_confirm: "Supprimer cette séance?" } } %>
```

Buttons must not look like Bootstrap: no rounded boxes in a row. Labels are Barlow in small caps.

- `.btn--primary`: the gold main action, one per screen, 52 px. A block with a cut bottom-right corner on a hard gold shadow (`--accent-shadow`) that it presses into when clicked.
- `.btn--secondary`: green underlined text. `.btn--danger`: red underlined text. `.btn--ghost`: plain muted text. None of them has a box.
- `button_arrow` (`LayoutHelper`) adds the arrow that slides on hover. Forward actions (primary, secondary) carry it; `StudioFormBuilder#submit` adds it to those two variants itself.
- `.btn--block` for full width (a form's actions do this on a phone already).

### Badges

```erb
<span class="badge badge--chargee">Présent·e</span>
<span class="badge badge--absence">Absence</span>
<span class="badge badge--moins24">-24h</span>
<span class="badge badge--overrun">12 mois + 17 j</span>
<span class="badge badge--planned">Planifié</span>
<span class="badge badge--warning">Suspendu</span>
<span class="badge badge--unconfirmed">Non confirmée</span>
<span class="badge badge--retire">Retiré de Fliip</span>
<span class="badge badge--neutral">Toutes les séances utilisées</span>
<span class="text-unconfirmed">Non confirmée</span>
```

The outcome colours mean only the outcome: Présent·e green, Absence yellow, -24h red. The yellow (hue 58) stays apart from the gold accent and from the « Non confirmée » / « à définir » sand (`--badge-unconfirmed`). Service states use their own tokens (`--planned`, `--warning`). `.badge--neutral` is for inactive states and « Toutes les séances utilisées ». `.text-unconfirmed` is the plain-text form.

A service's status badge comes from `service_status_badge(svc)` (`ServiceBadgesHelper`): « Retiré de Fliip » when the service or its client is removed from Fliip, « Toutes les séances utilisées » when a set allocation is used up, else the Fliip status (Actif `--chargee`, Planifié `--planned`, Suspendu `--warning`, others `--neutral`). `contract_status_badge(contract)` does the same for an abonnement.

### Alerts

```erb
<div class="alert alert--moins24" role="alert">
  <%= icon_svg(LayoutHelper::WARNING_ICON, size: 22) %>
  <strong>Aucune absence restante : cette séance sera déduite du forfait (-24h).</strong>
</div>
```

A warning that can't be missed, full width in a status's badge colours (`.alert--moins24`: the -24h colours as background and border), with an icon and bold text. `role="alert"` makes screen readers announce it when it appears; toggle it with `hidden`. For errors use the flash (`.flash--alert`) instead. `.alert--warning` uses the warning badge colours for a caution that isn't an error (« Donnez-le en personne », on a reset password).

### Confirm dialog

A native `<dialog class="dialog">` (`.dialog__title`, `.dialog__body`, `.dialog__actions`) opened with `showModal()`, its buttons as text (`.btn--ghost` to cancel, `.btn--secondary` to go on). `confirm_dialog_controller.js` uses it on Saisir before saving a séance. It asks one question at a time: first when the date is outside the service's dates (« Continuer » / « Annuler »), then when the client is absent (« Confirmer l'absence » / « Revenir »), stating the absence used and how many are left, or that a -24h deducts a séance.

### Cards and stat tiles

```erb
<section class="card card--top">
  <h1>Ysolde Brisebois</h1>
  <div class="stats">
    <div class="stat"><span class="stat__value">10</span><span class="stat__label">séances restantes</span></div>
  </div>
</section>

<article class="card">…</article>
```

`.card--top` is the one key-information card at the top of Service and Client pages.

### Copy to clipboard

```erb
<section class="card card--top" data-controller="clipboard">
  <span class="signup-code signup-code--large" data-clipboard-target="source">K7M3QPZX</span>
  <button type="button" class="btn btn--secondary" data-clipboard-target="button" data-action="clipboard#copy">Copier</button>
</section>
```

`clipboard_controller.js` copies the source's text; the button reads « Copié » for two seconds. `.signup-code` sets a code in `--font-mono` (Codes d'inscription); `.password-reveal__value` does the same for a reset password, smaller so twelve characters fit at 375 px.

A secret shown once (a reset password) is rendered from the POST, not redirected to: the form opts out of Turbo (`data-turbo="false"`, asking through `confirm_controller.js` since `data-turbo-confirm` needs Turbo), the response sends `Cache-Control: no-store`, and the view calls `turbo_exempts_page_from_cache` (the layout yields `:head`).

### Tabs

Server-rendered links with a `?tab=` param:

```erb
<nav class="tabs" aria-label="Sections">
  <%= link_to "Services (2)", fliip_user_path(@client, tab: "services"), class: "tabs__tab",
        aria: { current: (@tab == "services" ? "page" : nil) } %>
</nav>
```

### Lists and tables

```erb
<ul class="list until-tablet">
  <li class="card">…</li>
</ul>

<table class="table from-tablet">
  <thead><tr><th>Date</th><th>Client·e</th></tr></thead>
  <tbody><tr><td>13/11/2026</td><td>Ysolde Brisebois</td></tr></tbody>
</table>
```

`.until-tablet` shows only below 768 px and `.from-tablet` only from 768 px: when a page needs both, render the cards with one and the table with the other.

Counts edited in bulk (Allocations) use `.cell-input` (séances step by 0.5, absences by 1): a compact 64 px number box with a green border, gold when focused or changed (`.is-changed`), red with `.cell-input--invalid`. A `.suggest` pill next to it is a hint the user clicks to fill the box. The pay category is the same box as a select (`.cell-input--select`, blank « À définir »), under the counts in the queue and on a line's second row under the name in « Mode correction »; read-only, that row shows the category's name. See `allocations/_count_input`, `allocations/_category_select` and `application/_allocations.scss`.

### Search pages and client cards

```erb
<%= form_with url: fliip_users_path, method: :get, class: "search-form", role: "search" do %>
  <div class="field search-form__field">
    <label class="field__box" for="query">
      <span class="field__label">Nom, courriel ou téléphone</span>
      <%= search_field_tag :query, @query, id: "query", class: "field__input" %>
    </label>
  </div>
  <button type="submit" class="btn btn--primary">Rechercher</button>
<% end %>

<div class="client-list">
  <div class="client-list__head" aria-hidden="true"><span>Client</span>…</div>
  <ul class="list"><%= render partial: "fliip_users/client_card", collection: @fliip_users, as: :client, locals: { recent: … } %></ul>
</div>

<%= render "shared/pager", pagy: @pagy %>
```

The search bar stacks on a phone and sits beside its button from 768 px. Its field is `.field--compact`: one line, 44 px, the label visually hidden and the placeholder saying what to type. A client is a `.client-card` on every width: stacked on a phone, its parts in columns under `.client-list__head` from 1024 px, so desktop rows stand out from the page like the phone cards. The name's `.client-card__link` covers the card; a link inside it (the service) sits above with `position: relative; z-index: 1`. `client_avatar(client)` shows the Fliip photo or the initials.

`render "shared/pager", pagy: @pagy` gives page links (‹ 1 … 5 6 7 … 41 ›, from `pager_series`) and a « go to page » box (type a number, press Enter), all keeping the request's other params, such as the search. Put it above the list in a `.list-toolbar` beside the count, and again under the list.

### Client and Service pages

```erb
<div class="page-bar">
  <%= back_link_to "Clients", fliip_users_path %>
  <%= button_to refresh_fliip_user_path(client.remote_id), class: "btn btn--secondary btn--small" do %>…<% end %>
</div>

<ul class="list card-grid">
  <%= render partial: "fliip_services/card", collection: services, as: :service, locals: { show_client: false } %>
</ul>
<p class="empty-state">Aucun service.</p>

<dl class="facts">
  <div><dt>Membre depuis</dt><dd>01/01/2025</dd></div>
  <div class="facts__wide"><dt>Adresse</dt><dd>…</dd></div>
</dl>
```

- `.page-bar`: the back link on the left, a page action on the right (`.btn--small` is a 13 px text button).
- `.client-page`: the top card, then the tabs; from 1024 px the top card is a sticky 360 px column beside them.
- `fliip_services/_card`: a service as a card linking to its Service page (name, `service_status_badge`, dates with the overrun, bars, counts, IDs). `show_client: true` makes the client's name the card's title, with the service name under it (lists scanned by client: Mes services, Échéances); `trainers: [names]` adds an « Entraîneur·e·s : … » line (« — » when the list is empty; leave it out to show no line). A service removed from Fliip shows « historique seulement » and no bars or counts; an allocation not set yet shows « Allocation à définir » and no Séances bar.
- `fliip_services/_bars`: the two thin bars, Temps and Séances, each with its label and percentage above.
- `service_bar(label, percent, colour_class, aside: nil)` (`FliipServicesHelper`) renders one of those bars. With `aside`, the label row reads « Séances · 17 % » on the left and the aside (« 2 / 12 · 10 restantes ») on the right; `.service-bars--detail` makes them thicker (the Service page).
- The Service page: `.service-page__side` holds the top card (`.service-top__*`) and the gold « Saisir une séance » button, or `.service-page__blocked` with `booking_block_reason`, in the `.client-page` left column.
- `sessions/_seance` (locals `session:`, `context:`, `number:`, `trainer_id:`): a séance on every rebuilt page, in its own Turbo frame (`dom_id(session)`, `.seance-frame`). `context` is nil (the Service page), « saisir », « confirmations » or « recentes »; `SessionsHelper::SEANCE_CARD_PARTS` says what each shows (checkbox, client and service, usage bars, trainer, status). The parts keep one order: checkbox, « Séance #N », or « Absence #N » for an Absence, numbered apart (a -24h counts as a séance; `number`, from `FliipService#numbered_sessions` or `Session.numbers_for(list)`, one query for a list) over the presence badge, client and service, the duration pill, the date block (`seance_datetime`, « créée », `confirmation_status` for admins only (`show_confirmation?`)), the trainer and « Saisie par », the usage (`fliip_services/_bars` and counts; call `FliipService.preload_usage` for a list), the note, then `sessions/_card_actions` stacked. The frame's width picks the layout (`application/_seance_row.scss`, container queries): narrow, Saisir's card for every context but the Service page (`.seance-row--compact`: client, service and date · duration on the left, the badge over the bars on the right, buttons under the left column, the note last), and the Service page's own card; wide, the Service page's row (from 720 px of frame on the Service page, 1000 px on Confirmations, 1080 px on Séances récentes), each context with its own column template so a list's rows line up without a subgrid. `sessions/_seance_head` names the columns over Confirmations and Séances récentes, in a frame of its own so it follows the same query. An Absence or a -24h séance gets the stripe and tint (`.seance-card--absence`, `.seance-card--moins24`).
- Editing a séance in place: every `sessions/_seance` sits in its own Turbo frame. `sessions/_card_actions` shows « Modifier » (`.btn--secondary.btn--small`) and « Supprimer » (`.btn--danger.btn--small`, with `turbo_confirm`) when `policy(session).update?` / `destroy?` allow; pass the card's `context` (and `trainer_id:` from Saisir). « Modifier » swaps in `sessions/_edit_card` (`.seance-card.seance-edit`), as tiles with a small gold label above a left-aligned value, like the Confirmations filters (no `.form-rows`, no icons): date, heure, présence and durée (pills) on one line, then the trainer (admins) and the note side by side, by container queries on the card so it fits the Service page and Saisir's side column alike. « Absent·e » takes the Absence colours. Then the same outcome preview as Saisir (`seance_outcome_controller.js` with this séance's usage given back as values) and the same « Confirmer l'absence » dialog (`sessions/_confirm_dialog`) when the edit makes a present séance absent. « Enregistrer » is secondary: the page's gold button stays its main action. `SessionsController` answers saves and deletes with Turbo Streams that replace the Service page's top column (`fliip_services/_summary`, `dom_id(service, :summary)`), its séance list (`fliip_services/_sessions`, `dom_id(service, :sessions)`) and the tab count, or Saisir's `recent_sessions` frame (`bookings/_recent_sessions`); on Confirmations and Séances récentes they replace the séance's own row, numbered by `Session.numbers_for`, and a delete removes `dom_id(session, :item)` (on Confirmations the trainer's count drops too, or the trainer's section goes once nothing is left to confirm).
- `consultations/_card` (locals `consultation:`, `context:` « saisir », « client » or « service »): a consultation on every rebuilt page, in its own Turbo frame (`dom_id(consultation)`, `.seance-frame`), laid out like a séance row. Stacked in a narrow frame (Saisir's side column): the prospect's name with the Présent·e / Absent·e badge, their phone (`format_phone`) and email, the date (`seance_datetime`) · duration with the created date and `confirmation_status` for admins only (`show_confirmation?`), the trainer, « Saisie par » when someone else entered it and « liée à <service> » (not on the Service page), the note when there is one, then « Modifier » and « Supprimer » (with `turbo_confirm`) when the policy allows. A row from 860 px of frame (Client and Service pages), in the séance row's columns: « Consultation » over the badge, the prospect and contact, the date block, the people, the note, the buttons stacked. An absent prospect gets the Absence stripe. Each list item has the id `dom_id(consultation, :item)`, so a delete removes it; on the Client and Service pages the tab count (`dom_id(owner, :consultations_count)`) is refreshed too. « Modifier » swaps in `consultations/_edit_card`, in the séance edit card's tiles: prénom, nom, courriel and téléphone (`.seance-edit__who`), then date, heure, présence and durée, then the trainer (admins) and the note, with « Téléphone ou courriel requis » on the buttons' line. `ConsultationsController` answers with Turbo Streams.
- `fliip_contracts/_card` (abonnement).
- `.card-grid`: a list of cards in one column. Service, abonnement and consultation cards are cards on a phone and rows from 1024 px (the service row: title, service and IDs; status; dates; bars and counts), so a list reads like the Clients list on desktop. `.empty-state`: a tab or list with nothing in it.
- `.filter-toggles`: checkbox toggles that filter a list, in a GET form that submits on change (`data-controller="autosubmit"`, `data-action="change->autosubmit#submit"`), each a hand-written `label.checkbox` › `.checkbox__input` + `.checkbox__label`. Put it in the `.list-toolbar` beside the count.

```erb
<%= form_with url: my_services_path, method: :get, class: "filter-toggles",
      data: { controller: "autosubmit", action: "change->autosubmit#submit" } do %>
  <label class="checkbox">
    <%= check_box_tag :inactifs, "1", @show_inactive, class: "checkbox__input" %>
    <span class="checkbox__label">Inactifs</span>
  </label>
<% end %>
```
- Séances récentes (`oversight/recent_sessions`): the trainer filter, then 50 past séances a page as `sessions/_seance` rows with `context: "recentes"` (each `<li>` is `dom_id(session, :item)`), under `sessions/_seance_head`. The client's name links to the service; « Modifier » and « Supprimer » follow the policy.
- `.facts`: short label-over-value facts in two columns (`.facts--3` for three); `.facts__wide` spans the row.
- Phones always go through `format_phone(raw)` and `phone_href(raw)` (`PhoneHelper`): « (514) 555-0142 », « +33 6 12 34 56 78 », other countries as « +44 7700900123 ». Something that isn't a phone number (« us ») shows as stored, with no link.
- `format_count(1.5)` (`CountsHelper`) shows séance and absence counts: « 1,5 », « 12 », never « 12.0 ».

### Saisir

`bookings/new` (`BookingPage` concern, shared with the create actions that re-render it). The client is a URL param (`new_seance_path(fliip_user_id:, fliip_service_id:)`): the client field (`client_search_controller.js`) fetches `.suggestion` links into the `client_suggestions` frame, and the chosen client shows as a `.chosen-client` card with « Changer ».

- `bookings/_service_option` (`service:`, `checked:`): a service as a `.service-option` radio card (name, séances and absences left, end date, IDs), or `.service-option--blocked` with `booking_block_reason`. One per row on every width (`.service-options`).
- The form column (`.saisir__main`) is the `.form-rows` wrapper (see « Rows: the Saisir variant »). The form: the presence `switch` (Présent·e by default), the services, the trainer (admins), the « Quand » group (Date, Heure and Durée on one row from 768 px) and the note. Its gold button sits in the `.ticket` (« Récapitulatif »: the day, time and duration, client, service, trainer, the outcome badge and its warnings), beside the form from 1024 px and under it on a phone. `form_summary_controller.js` keeps the ticket in step with the form. The consultation tab has the same layout: the prospect (prénom, nom, courriel, téléphone, with « Téléphone ou courriel requis » under them), presence, the trainer (admins), date, heure and durée, and the note; under its ticket, my 10 latest consultations as `consultations/_card` (`context: "saisir"`), editable in place.
- Semi-privé (behind the `timesheet` switch for employees and managers, `SessionPolicy#book_semi_prive_group?`; while it is off they book a semi-privé service as a single séance and none of this is drawn): the séance form opens on the client block (`.client-group`): the chosen client's card and services. A service whose allocation is Semi-privé (`data-semi-prive` on its radio) turns it into one group block, joined by a gold rule, with the other clients stacked right under the first (`semi_prive_controller.js`); blocked services are hidden there so the rows stay close. Each other client is a `<fieldset>` around a Turbo Frame (`bookings/_semi_prive_member`, reloaded from `BookingsController#member` when a client is picked or changed): the client search (`client_search_controller.js` with `member:` on the suggestions) or the chosen client with their semi-privé services. Hidden rows and the closed section are `disabled`, so they don't submit. « Ajouter un client » shows the next row (up to 4 clients), « Retirer » empties one. Each client has their own optional « Note » (`bookings/_semi_prive_note`): the first client's (`semi_prive[first_note]`) in their block, the others' in their rows (`semi_prive[members][i][note]`). While the group is open, the séance's own note under « Quand » is hidden and `disabled`, so each séance saves only its client's note. The presence switch follows the block. The ticket then lists every client with their service and outcome (`bookings/_ticket_client`, `SessionsHelper#semi_prive_ticket_line`, redrawn by the controller) instead of Client·e, Service and the one outcome, and the confirmation dialog lists the same lines (`data-dialog-line`). `SessionsController#create` saves the group (`SemiPriveGroup`) all or nothing; on failure each client's errors show in their block and the group's (and the shared time, duration and trainer errors) at the top of the block.
- The ticket's outcome: « Enregistrée comme » with the outcome badge and the absence line, then the `.alert--moins24` block. `seance_outcome_preview(session)` (`SessionsHelper`) renders the state on the server and `seance_outcome_controller.js` updates it as the service, presence and duration change.
- Confirmations (`confirmations/index`, `GET /confirmations`, admins; the old `confirmations/seances` and `confirmations/consultations` URLs redirect to it): a GET filter form that submits on change (pay period select from `PayPeriod#label`, trainer, client or prospect name), then the period's unconfirmed séances, semi-privé groups and consultations together (`ConfirmationList`), grouped by trainer (`.confirm-group`, oldest first) under one `sessions/_seance_head`. A séance is a `sessions/_seance` with `context: "confirmations"` (its `<li>` is `dom_id(session, :item)`). A consultation is a `confirmations/_consultation` row in the same columns (« Consultation » over the presence, prospect and phone, the duration, when, « liée à » or « Aucun achat », note, « Modifier » / « Supprimer »); `ConsultationsController` draws it back after an edit when `context` is « confirmations ». A semi-privé group is one `confirmations/_group` row (« Semi-privé », its clients each linking to their service, each client's outcome, their notes; no buttons) with one checkbox (`semi_prive_group_ids[]`) that confirms every séance in it. « Supprimer » on a row removes it and updates the trainer's count (« N à confirmer », `ConfirmationList.left_for`, a group counting once), or the trainer's section once nothing is left. The checkboxes (`session_ids[]`, `semi_prive_group_ids[]`, `consultation_ids[]`) belong to an empty `#confirm_form` through their `form` attribute, so a row's edit card never nests forms; one PATCH confirms them all and one flash gives the counts. `confirm_selection_controller.js` runs the page's « Tout sélectionner » (shown only with several trainers) and each trainer's checkbox, labelled by the trainer's name, and counts the gold « Confirmer (N) », which sticks to the bottom of the screen (`.confirmations__bar`). `.confirmations__earlier` is the notice about séances and consultations left unconfirmed in earlier periods.
- `segmented` can take `"1"`/`"0"` values for a boolean; `base_errors(also: [:occurred_at])` adds the full messages of attributes the form has no field for.

### Dashboard

`dashboards/show` (`application/_dashboard.scss`), built from `ServiceWatch`:

```erb
<%= render "dashboards/tiles", watch: @watch, filter: @filter %>
<ul class="list"><%= render partial: "dashboards/line", collection: @lines %></ul>
```

- Count tiles (`.count-tiles`, `.count-tile`): a number and its label, one tile per filter in `DashboardsHelper::TILES`, each a link to `?filtre=`. The left edge takes the flag's colour (`.count-tile--danger`, `--warning`, `--planned`, `--neutral`, `--all`); the chosen tile has `aria-current` and a gold outline. Two per row on a phone, three from 768 px, six from 1024 px.
- A service line (`dashboards/_line`, `.watch-line`): a card on a phone, four columns from 1024 px (client and service, pace bar, end date and séances left, flags).
- Pace bar (`pace_bar(line)`, `.pace`): séances used as an inline SVG in `ProgressHelper`'s colours, with a gold tick (`.pace__time`) at the time elapsed. Its label is in `aria-label` and in the text under it.
- Flags (`watch_flag(flag)`): `.flag` pills, always with their label (GLOSSARY.md « Flag »). `.flag--planned` and `.flag--neutral` join Personnel's `.flag--danger` and `.flag--warning`.
- Scope: managers and above get « Toute l'équipe » / « Mes services » `.tabs` (`?vue=moi`); a trainer card narrows the page to one trainer (`?entraineur=`, a `back_link_to` returns). Tiles and pages keep `entraineur` and `vue`; the tiles count the whole scope, the list shows 50 a page (`shared/pager`).
- Trainer cards (`dashboards/_trainer_card`, `.trainer-cards`, `.trainer-card`): the whole card is a link. One column on a phone, two from 768 px, three from 1280 px. `health_bar(health)` (`.health`) stacks the trainer's services as en retard, se terminent, sans séance, à l'heure; `.health-legend` explains the colours once above the cards.
- Administration (`dashboards/_administration`, admins, not on one trainer's page): above the tabs, four `.count-tile` links (`.count-tiles--admin`): this pay period's séances and consultations to confirm, allocations « à définir », consultations to link; then « Synchronisation Fliip » as a secondary link to that page.
- Client names are preloaded for the page's lines only (`ServiceWatch.preload_clients`), not for the whole scope.

### Feuille de temps

`timesheets/show` (`application/_timesheet.scss`, `TimesheetsHelper`), from `Timesheet`: a staff member's timesheet for one pay period. The layout was picked from prototypes twice: branch `paullanza/79-timesheet-prototype` (variant B, the grid), then `paullanza/243-timesheet-prototype` (variant A, « Grille + panneau du jour », ENG-243).

- One URL for every timesheet: `/feuille-de-temps` is the signed-in staff member's own, `/feuille-de-temps?personnel=<user id>` someone else's (`TimesheetPolicy`; employees only ever see their own), with `?periode=` and `?jour=` beside it (`timesheet_page_path`, `timesheet_person_path`). The old `/feuilles-de-temps/personnel/:user_id` is a permanent redirect to it, keeping `periode` and `jour`. The nav marks « Feuille de temps » on one's own, « Plus » otherwise.
- The header: the name, then the period picker (`.period-picker`: ‹ and › as `pager__step` links, stopping at the first kept period and at the current period, around a `?periode=` select that submits on change, keeping `personnel` in a hidden field). It keeps a fixed 300 px from 768 px, so its longest label shows in full. For those who see « Feuilles de temps » (`policy(Timesheet).index?`: admins, and managers once `timesheet_transmission` is on), on every timesheet, their own included: « ‹ Feuilles de temps » above the name, a « Personnel » menu before the period picker (`timesheets/_staff_picker`, `form.staff-picker`, a GET form that submits on change with « Afficher » under `<noscript>`; it takes the room left and cuts long names; stacked on a phone) listing the period page's staff in its order with the owner selected (added first when not on the list), and under the header `timesheets/_staff_pager` (`.staff-pager`): « ‹ Précédent » and « Suivant › », each with the name of who it opens on a second line (cut with « … », in full in its title), « 3 sur 7 » between them, greyed out at the ends. Someone not on the list (an account newer than the period, an inactive staff member without hours) has no position, and « Suivant › » opens the first. Changing person keeps the period and closes the panel.
- The status (`timesheets/_status`, `.timesheet-status`, where `TimesheetPolicy#show_status?` allows it: admins always, everyone else once `timesheet_transmission` is on): a band under the header with « Statut », the badge (`timesheet_status_badge`: Ouverte `--planned`, Fermée `--warning`, Vérifiée `--chargee`, Transmise `--neutral`) and a muted line (`timesheet_status_hint`). Then, for admins where the status allows them, « Vérifier » (secondary), « Rouvrir » (ghost) and « Transmettre » (secondary, with `turbo_confirm`), small `button_to`s that redirect back with a notice.
- The entry deadline (`timesheets/_deadline`, `.timesheet-deadline`): on one's own timesheet while it is open (`TimesheetPolicy#show_deadline?`: `Timesheet#open?`, and not for admins and super admins, who enter hours until Transmise), a small line with a gold rule under the status, « Vous avez jusqu'au dimanche 17 janvier à minuit pour entrer vos heures et vos notes. » (`timesheet_deadline_note`, the Sunday from `Timesheet#open_until`). Not on someone else's timesheet, and gone once it closes.
- A super admin's changes to a Transmise timesheet (ADR 0004, `Timesheet#change_transmitted`): above the status, one `.alert--warning` each (`timesheets/_transmitted_changes`, in `#timesheet_transmitted_changes`, a `display: contents` slot), newest first, for everyone who sees the timesheet: « Modifiée après transmission par … le dd/mm/yyyy à HH:MM », the cell before → after and « Raison : « … » ». Under the status, super admins only (`TimesheetPolicy#change_transmitted?`), « Modifier la feuille transmise »: a `<details>` (`timesheets/_transmitted_change_form`) holding Jour, Colonne, Nouvelles heures and the required Raison.
- The top bar (`timesheets/_totals`, `section#timesheet_totals.timesheet-totals`): every total on the page. One `.timesheet-tile` per pay category (`Timesheet::PAY_CATEGORIES`, labels in `TIMESHEET_CATEGORY_LABELS`), then Total, each topped with its category's colour (`--cat-*`, gold for Total). Each card has the period's hours, then two blocks side by side, « Sem. 1 » and « Sem. 2 », as payroll enters them (`timesheet_total_cards`, from `Timesheet#payroll_weeks`): week 1 includes the ajustements, with « (dont +1,5 ajust.) » under it (`dd.timesheet-tile__share`) for those who see them. Cards share their two rows through `subgrid`, so the week blocks line up across cards. Two cards a row on a phone (Total spans its own row), four from 600 px, seven from 1024 px. A card at 0 is muted.
- The grid (`timesheets/_sheet`, `table.ts`) and its panel sit in `.ts-layout` (`timesheet_panel_controller.js`). The grid: one table for the 14 days, a band per week (`.ts__week`), then each day in its own `<tbody>` (`timesheets/_day`). Columns follow `TimesheetsHelper::TIMESHEET_GROUPS`: Date, Admin, CEG, Comptoir, Ent. privé (Doss., Prés., Abs.), Semi-privé and Serv. spéciaux (Prés., Abs.), Total; no Notes column. The date column is 128 px, hour columns 60 px, Total 64 px (120, 54 and 58 from 1200 px, so the grid fits beside the panel); a day's empty cells stay blank. On a phone the grid scrolls sideways in its own box (`.timesheet-sheet`), header and date column fixed; from 1024 px its two-level header sticks under the nav.
- A day's date cell links to its panel (`a.ts__open`, `?jour=YYYY-MM-DD` without JS) and carries its marks (`timesheets/_day_marks`, `#ts-marks-YYYY-MM-DD`): the count of séances and consultations, and ✎ (with the count past one) when it has notes (`.ts__mark`, `.ts__mark--note`). The whole row (`.ts__row`) opens the panel too, except its inputs; the open row is shaded with a gold rule on its left (`.is-selected`).
- « Ajustements » (`timesheets/_adjustments`, `tbody#timesheet_adjustments_row`, `.ts__adjust`), for those who see hours corrections (`TimesheetPolicy#show_corrections?`: admins always, everyone else once `timesheet_corrections` is on): the grid's first row, above week 1, with the corrections' signed hours added up by column, their total and their count by the label. It opens the « Ajustements » panel like a day. The UI calls hours corrections « Ajustements » everywhere.
- The panel (`aside.ts-panel`): from 1200 px a 400 px sticky column on the grid's right; below that, the journal sits under the grid and an open day or « Ajustements » rises as a sheet from the bottom (75 % of the screen, safe-area padded). One panel open at a time; clicking the open row again, « Fermer » (✕, `.ts-panel__close`) or Escape closes it. The open key goes in the URL (`?jour=`, `history.replaceState`), and the server renders that panel open on load (`TimesheetsController#open_panel`: a day of the period, or `ajustements` for those who see them). Every panel is rendered with the page, hidden; there is no route per panel.
  - With nothing open: a hint, then « Journal des modifications » (`timesheets/_log`, `section#timesheet_log`): the `TimesheetLogEntry`s, newest first, grouped by the day they were made (`timesheet_log_days`: « Aujourd'hui », « Hier », then « Lundi 4 janvier »). Each entry (`.ts-log__entry`, tinted by `.ts-log--<tone>`): a coloured tag (`timesheet_log_tag`: Heures, Note, Statut, Ajustement, Ajustement auto., Après transmission), the day it is about (`timesheet_log_about`: « mar. 05/01 », or « pour le » an ajustement's day worked) and the time; the change itself in bold (`timesheet_log_what`: « Admin ~~0 h~~ → 2 h », « Ent. privé, Présent +1 h », the status badges, « Note modifiée »); the why in italics, cut at three lines (`timesheet_log_why`: « Raison » and the reason, an ajustement's note, a note's text with the old one struck); then who, or « Automatique ». Empty, it says « Aucune modification par une autre personne. »
  - A day (`timesheets/_day_panel`, `section#jour-YYYY-MM-DD`): « Mardi 5 janvier », its total and mix (`timesheets/_day_summary`, `#ts-day-summary-YYYY-MM-DD`, `timesheet_day_mix`: « 5,5 h · Privé 2 · Semi 1 »); its séances and consultations as a compact table (`timesheets/_day_items`, `table.ts-items`: Heure, Client linking to the service, Type, Durée, Résultat badge; a semi-privé group is one line listing its clients); then its notes (`timesheets/_notes`, `#notes-YYYY-MM-DD`), oldest first, each in its own frame (`timesheets/_note`, `dom_id(note)`) with its author and « dd/mm/yyyy HH:MM », « Modifiée par … le … » once edited, and « Modifier » / « Supprimer » where `TimesheetNotePolicy` allows them (« Modifier » loads `timesheets/_note_form` into the frame; « Annuler » loads the note back from `GET /feuille-de-temps/notes/:id`), then the form to add one while `TimesheetNotePolicy#create?` allows it. Admins only (`TimesheetPolicy#show_category_to_define?`) see « À définir » for a séance whose allocation has no pay category; others see « Privé ». The timesheet never shows whether a séance is confirmed.
  - « Ajustements » (`section#ajustements-panel`, body `timesheets/_adjustments_panel`, `#ajustements`): each correction with its signed hours (`.ts-adjustment__hours`, red when negative), column, « pour le » the day worked, the note, for an automatic one (ENG-229) the séance or consultation behind it (`timesheet_correction_source`, linking to the Transmise timesheet it makes up for), who added it (« Automatique » for none) and when, and « Supprimer » where `TimesheetCorrectionPolicy#destroy?` allows it (never on an automatic one) (on a Transmise timesheet, a `<details>` asking for the reason); then « Ajouter un ajustement » (`timesheets/_correction_form`, `#timesheet_correction_form`) while `TimesheetPolicy#add_corrections?` allows it: Colonne (`TimesheetPolicy#correction_columns`), Heures (signed), Jour travaillé (before the period), Note, and on a Transmise timesheet « Raison de la modification ».
- Hours show through `timesheet_hours`: decimal (« 1,5 »), with the same hours as hh:mm (« 1h30 », `timesheet_hhmm`) on a smaller muted line under them (`span.ts-hhmm`) behind the `timesheet_hhmm` switch (`TimesheetPolicy#show_hhmm?`; admins always). The top bar always shows « 0h00 » for zero (`zero_hhmm: true`). Inputs, the « Ajustements » row and the journal stay decimal.
- Entered hours (`timesheets/_entry_cell`): where `TimesheetPolicy#enter_hours_on?` allows it, the Admin, CEG, Comptoir and Dossiers cells are each a one-input form (`f.cell`) that saves when its value changes (`autosubmit_controller.js`).
- Without a reload, by Turbo Stream: entered hours (`TimesheetEntriesController`) replace the cell (`timesheet_cell_id`), the day's total in the grid and its panel, the top bar and the journal, and a refused value stays in its cell, marked, with « Admin, lun. 21/12 : … » in the flash. A note added, edited or deleted (`TimesheetNotesController`) replaces the day's notes, its marks and the journal. An ajustement added or removed (`TimesheetCorrectionsController`) replaces the « Ajustements » row and panel, the top bar, the journal and the changes after transmission, with the notice in the flash; a refused one draws the form again with its errors. The panel stays open throughout. Without Turbo each redirects back to the timesheet.

### Feuilles de temps

`timesheets/index` (`application/_timesheet_period.scss`), for managers and above (`TimesheetPolicy#index?`; managers once `timesheet_transmission` is on), variant D of `paullanza/243-timesheet-prototype`: every staff member of a pay period (`Timesheet.for_staff_in`, through `TimesheetPolicy::Scope`: super admins are never listed, except to themselves; `TimesheetsController#period_timesheets` hides an inactive staff member whose timesheet has no hours for the period, ajustements included, the one list the page, the pager and the staff menu read; hidden timesheets are still transmitted and in the CSV, and « Transmettre les vérifiées » counts them), with the same header and period picker as « Feuille de temps ». One `table.timesheet-period` in a `.table-scroll`, a `<tbody>` per staff member with two rows, « Sem. 1 » over « Sem. 2 », as payroll enters them (`Timesheet#payroll_weeks`): a column per pay category (`TIMESHEET_CATEGORY_LABELS`, the header underlined in its `--cat-*` colour), then the week's total. Week 1 includes the ajustements: its cells that do are marked « ± » (`timesheet_payroll_cell`, `.timesheet-period__adj`), whose title (and hidden text) says « dont +1,5 ajust. ». The name (linking to that staff member's timesheet, with their role), the status badge (`.timesheet-period__status`), the period's total (`.timesheet-period__period`) and the note count (✎, `.timesheet-period__notes`, one grouped query) span both rows. Empty cells for 0, hours through `timesheet_hours` (with the hh:mm line where allowed). A two-row footer (`tfoot.timesheet-period__footer`) adds up everyone shown, Sem. 1 over Sem. 2, with the period. The name stays fixed on the left while the table scrolls sideways on a phone. The rows read hours only (`Timesheet#totals_only!`: no clients, no ajustement authors). With no `?periode=`, the page opens on the oldest period with a timesheet not yet Transmise. Admins get a `.timesheet-status` band under the header while the period has Vérifiée timesheets: their count and « Transmettre les vérifiées » (with `turbo_confirm`), and the payroll CSV downloads. There are no per-row checkboxes or bulk actions: « Vérifier » works one timesheet at a time and « Transmettre » on the whole period. Each name opens that staff member's « Feuille de temps » (`?personnel=`), whose pager and staff menu follow this list. The page sits under « Plus » in the nav.

### Synchronisation Fliip

`syncs/show` (`application/_syncs.scss`), from `SyncStatus`: one `.sync-job` card per sync job (`syncs/_job`), side by side from 768 px, with the job's badges (« En cours » `--planned`, « En attente » `--neutral`, « En échec » `.badge--danger`, « Réussie » `--chargee`), its schedule, and `.facts` for the last success, the last failure and its error's first line. Then the link to Tâches (`/jobs`, `data-turbo="false"`), and last the `.sync-manual` card: the full sync is kept hard to hit by accident, so it has no gold button. A small text button (« Lancer maintenant… », off while a full sync runs or waits, and `SyncsController#create` refuses then too) opens a `.dialog` through `dialog_controller.js` (open, close; Escape closes it), where « Annuler » has the focus and « Lancer » submits. `.badge--danger` is a failure that isn't a séance outcome, in the « Retiré de Fliip » red.

### Progress bars

`bar_with_label(percent:, label:, bg_class:)` and the colour helpers in `ProgressHelper` work unchanged; `application/_progress.scss` styles their class names (`progress`, `progress-bar`, `bg-primary`, `bg-secondary`, `bg-warning`, `bg-orange`, `bg-danger`, `label-dark`, `label-light`).

### Flash

`notice` and `alert` render automatically in the layout. Notices close after 5 s; alerts stay until closed. Use `alert` for errors.

## Forms: StudioFormBuilder

Forms must not look like Bootstrap: no label stacked above an outlined box, no single narrow column on desktop, no full-width bar of a button on desktop. Every form uses the pieces below. `devise/registrations/new.html.erb` is the reference page.

### Fields: filled tiles

```erb
<%= form_with model: @user, url: profile_path, builder: StudioFormBuilder, class: "form" do |f| %>
  <%= f.base_errors %>
  <%= f.field :email, label: "Courriel", as: :email, autocomplete: "email" %>
  <%= f.field :password, label: "Mot de passe", as: :password, reveal: true, hint: "8 caractères minimum",
        label_aside: link_to("Mot de passe oublié?", password_help_path) %>
  <%= f.field :note, label: "Note", as: :textarea, field_class: "form-grid__wide" %>
  <%= f.code :signup_code_token, label: "Code reçu de votre gestionnaire", length: 8 %>
  <%= f.check :remember_me, label: "Se souvenir de moi" %>
  <%= f.segmented :duration, [ [ "1 h", "1.0" ], [ "30 min", "0.5" ] ], label: "Durée" %>
  <%= f.submit "Enregistrer" %>
<% end %>
```

A field is a filled tile (`.field__box`, `--surface-2`, no outline) holding its label in small caps and its input; the hint and error sit under the tile. Focus draws a gold underline on the tile and turns the label gold; an error draws a red underline and turns the label red.

- `field(attr, label:, as:, hint:, label_aside:, field_class:, reveal:, **input_options)`: `as` is `:text` (default), `:email`, `:password`, `:tel`, `:date`, `:time`, `:number`, `:search` or `:textarea`. With an error it adds `.field--invalid`, `aria-invalid="true"` and points `aria-describedby` at the hint and error. `label_aside` goes on the label's line inside the tile; `field_class` goes on the wrapper (`form-grid__wide`). `reveal: true` (every password form: sign in, sign up and « Mon profil ») adds the eye button that shows a password (`.field__reveal`, `password_visibility_controller.js`); it hides the password again on submit and before Turbo caches the page. Other options (`autocomplete`, `required`, `min`, `step`, …) go to the input.
- `code(attr, label:, length:, hint:, autofocus:)`: a fixed-length code typed into one cell per character, split in two halves. `code_input_controller.js` moves between cells, takes a paste, uppercases, and joins the cells into a hidden input, the only one that submits.
- `check(attr, label:)`: a checkbox inside its label.
- `select_field(attr, choices, label:, hint:, field_class:, include_blank:)`: a `<select>` in the same tile; `choices` is `[[label, value], …]`.
- `segmented(attr, choices, label:)`: radio buttons as a toggle in a `<fieldset>`; `choices` is `[[label, value], …]`, or `[label, value, html]` with attributes for the option's `<label>`. The option matching the current value is checked; the checked option uses `--brand`. An option with `hidden: true` is also disabled and never checked. « Durée » offers « 1 h » and « 30 min », or « 1 h 30 » alone on a 90-minute service (GLOSSARY.md « Séance »): the edit card renders only those (`seance_duration_choices`); Saisir renders all three and `seance_duration_controller.js` swaps them when the service changes (`booking_duration_choices`).
- `submit(label, variant: :primary, block: false)`: a `<button type="submit">` with `.btn--{variant}` (`:primary`, `:secondary`, `:ghost`, `:danger`).
- `base_errors`: errors on `:base` as a `.flash--alert` list above the fields.
- `cell(attr, label:, **input_options)`: a bare input filling a table cell (`.grid-cell`, in `_fields.scss`; the cell needs `position: relative`), for a grid of values such as « Feuille de temps »'s entered hours. No tile: `label` becomes its `aria-label`, and an error adds `.grid-cell--invalid`, `aria-invalid` and the message as its `title`; show the message in the flash too.

For a field the builder can't render (the Mapbox address box), write the tile by hand: `.field` (plus `.field--invalid` with an error) › `.field__box` › `.field__label` and the control, then `.field__error` after the box. For the address, put `data-controller="address-autocomplete"` and the `MAPBOX_API_KEY` value on the `.field__box`, with a hidden `address` input as the controller's `address` target; the controller inserts `<mapbox-search-box>` after it, borderless on the tile's background.

### Form layout

Mobile first, but on desktop a form is a full-page layout, not a phone column.

```erb
<%= form_with …, class: "form" do |f| %>
  <section class="form-section" aria-labelledby="partie-coordonnees">
    <header class="form-section__head"><h2 id="partie-coordonnees">Vos coordonnées</h2><span>Aide courte</span></header>
    <div class="form-grid">
      <%= f.field :first_name, label: "Prénom" %>
      <%= f.field :last_name, label: "Nom" %>
      <%= f.field :address, label: "Adresse", field_class: "form-grid__wide" %>
    </div>
  </section>
  <div class="form-actions"><%= f.submit "Enregistrer" %></div>
<% end %>
```

- `.form` stacks its children 16 px apart, 28 px when they are sections.
- `.form-section` groups related fields under a Barlow heading, with an optional short note on the right. Split any form of more than about five fields into sections.
- `.form-grid` lays the fields in two columns from 768 px, in source order (the mobile order); `.form-grid__wide` spans both.
- `.form-actions` closes the form: the button is full width on a phone, right-aligned under a rule from 768 px.

### In-place edit cards

An edit card replaces a list card in place (séances, consultations, adjustments), so it must stay compact: a tall form pushes the list around and reads as a full-page form.

- Short fields (date, heure, présence, durée) sit on one line, two per line when the card is narrow.
- Lay it out with container queries on the card, never viewport media queries: the same card sits in a wide main column (the Service page) or a narrow side column (Saisir).
- The note starts one line tall.
- Don't use `.form-rows`: those styles belong to Saisir's form column only. `sessions/_edit_card` is the reference.
- A séance in a semi-privé names the group's other clients in a `.seance-edit__group` tile above the fields, then warns in an `.alert--warning` (`role="note"`) that the date, time, duration, presence and trainer change for every client of the group (`Session#save_with_group`; each note stays its own). It puts « Retirer du groupe » (3 or 4 clients) and « Supprimer le groupe » under the form in `.seance-edit__group-actions`. On a list card, a séance of a semi-privé of 2 offers « Supprimer le groupe » instead of « Supprimer ».

### Rows: the Saisir variant

Saisir (`bookings/new`) reads its fields as settings-style rows. Put the page in a `.form-rows` wrapper; the builder's markup is the same, and `application/_form_rows.scss` restyles it only inside that wrapper. No other form uses it.

- A field is a row: an optional icon (`icon:` on `field`, `select_field` and `segmented`, an SVG path from `LayoutHelper`, such as `CALENDAR_ICON`, `CLOCK_ICON` or `DURATION_ICON`), the label on the left, and the value on the right in bold over a faint rule. The whole row is the click target. A textarea takes the whole row with its label above it.
- A `.form-grid` is the group's card, with a line between rows and a small-caps group title. `.form-grid--single` keeps one column. `.form-grid--when` puts Date, Heure and Durée on one row from 768 px and stacks them on a phone.
- `segmented` is a row with pills on the right, the chosen one gold.
- `switch(attr, choices, label:)`: the large two-option sliding switch, used for presence. It is full width and 58 px tall. The second option is the exception and takes the Absence colours when chosen. A label may carry an icon (`safe_join([ icon_svg(LayoutHelper::CHECK_ICON), "Présent·e" ])`).
- The gold button lives in the page's `.ticket` (`<button form="…">`), not in `.form-actions`.

### Signed-out pages: auth split

Sign in and sign up use `<div class="auth-split">`: a welcome panel (`.auth-split__panel`: `.eyebrow`, `.auth-split__title` as the page's `h1`, `.auth-split__lead`) and the form (`.auth-split__form`). On a phone they stack; from 1024 px the panel is a sticky card in a 300 px column beside the form. The way to the other page is an `.auth-switch` card (a line of context and a `.btn--secondary` link with `button_arrow`) inside `.form-actions`, after the gold button: under it on a phone, on its left from 768 px. A quiet link that belongs to the button (« Mot de passe oublié? » on sign in) goes with it in `.auth-submit`, after it in the HTML so Tab reaches it after the button. A sectioned form can list its parts in the panel with `.form-parts`; the part holding focus lights up gold through `:has` (see `.signup` in `application/_layout.scss`).

Validation messages are French (`config/locales/fr.yml`); field names come from `activerecord.attributes`. Add a model's attribute names there when its errors show with `full_messages`.
