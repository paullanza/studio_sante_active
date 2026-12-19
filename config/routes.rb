Rails.application.routes.draw do
  # =====================================================================
  # AUTHENTICATION (PUBLIC)
  # ---------------------------------------------------------------------
  # Devise provides sign up / sign in / password flows. All Devise paths
  # are public. Authorization is handled in controllers/policies.
  # =====================================================================
  # No email reset flow (the app sends no email): « Mot de passe oublié? »
  # explains who can reset a password instead. Registrations keep only
  # sign-up (below): accounts are deactivated, never deleted, and profiles
  # are edited through UsersController.
  devise_for :users, skip: [ :passwords, :registrations ]

  # Background jobs dashboard, for admins and above (MissionControlBaseController).
  mount MissionControl::Jobs::Engine, at: "/jobs"

  # Public landing page for users who are NOT authenticated. This points
  # to Devise's login form and becomes the site root for guests.
  devise_scope :user do
    unauthenticated do
      root to: "devise/sessions#new", as: :unauthenticated_root
    end

    get "mot-de-passe-oublie", to: "password_help#show", as: :password_help

    get "users/sign_up", to: "devise/registrations#new", as: :new_user_registration
    post "users", to: "devise/registrations#create", as: :user_registration
  end

  # =====================================================================
  # DASHBOARD — EVERY ROLE'S LANDING PAGE
  # ---------------------------------------------------------------------
  # Signed in, the site root is the dashboard. The old admin and manager
  # dashboards redirect to it.
  # =====================================================================
  authenticated :user do
    root to: "dashboards#show", as: :authenticated_root
  end

  get "dashboard", to: "dashboards#show", as: :dashboard
  get "admin/dashboard", to: redirect("/dashboard")
  get "manager/dashboard", to: redirect("/dashboard")

  # =====================================================================
  # CLIENTS (FLIIP USERS) — READ & SUGGESTIONS
  # ---------------------------------------------------------------------
  # Index/Show for client lookup and detail pages. `suggest` serves a
  # lightweight search endpoint (e.g., for the session creation page).
  # Refresh below pulls a fresh copy of a single Fliip user by remote_id.
  # =====================================================================
  resources :fliip_users, only: [:index, :show] do
    collection do
      get :suggest
    end
  end

  # Manually refresh a single Fliip user from the upstream API by
  # remote_id. Use when data is stale or after upstream changes.
  post "fliip_users/:remote_id/refresh", to: "fliip_users#refresh", as: :refresh_fliip_user

  # =====================================================================
  # ALLOCATIONS — SÉANCES AND ABSENCES ALLOWED PER KIND OF SERVICE
  # ---------------------------------------------------------------------
  # ServiceDefinition records, admins only. PATCH /allocations saves a batch:
  # the « à définir » queue, or the corrections made in « Mode correction ».
  # =====================================================================
  resources :allocations, only: [:index, :show]
  patch "allocations", to: "allocations#bulk_update", as: :bulk_update_allocations

  # =====================================================================
  # CODES D'INSCRIPTION (managers and above)
  # ---------------------------------------------------------------------
  # A code lets a new hire sign up: it lasts 14 days and works once.
  # =====================================================================
  resources :signup_codes, only: [:index, :create], path: "codes-inscription" do
    patch :deactivate, on: :member
  end

  # =====================================================================
  # CONFIRMATIONS (admins, before payroll)
  # ---------------------------------------------------------------------
  # A pay period's unconfirmed séances, semi-privé groups and consultations,
  # on one page: confirm them in bulk. The two tabs it replaced redirect to
  # it, filters and all.
  # =====================================================================
  get   "confirmations", to: "confirmations#index",   as: :confirmations
  patch "confirmations", to: "confirmations#confirm", as: :confirm_confirmations
  get   "confirmations/seances",       to: redirect { |_params, request| [ "/confirmations", request.query_string.presence ].compact.join("?") }
  get   "confirmations/consultations", to: redirect { |_params, request| [ "/confirmations", request.query_string.presence ].compact.join("?") }

  # =====================================================================
  # OVERSIGHT — FOLLOW-UP PAGES FOR MANAGERS AND ABOVE (« Plus » menu)
  # ---------------------------------------------------------------------
  # Échéances: services ending soon or ended recently, for renewals.
  # Séances récentes: the latest séances across the studio.
  # =====================================================================
  get "echeances",        to: "oversight#echeances",       as: :echeances
  get "seances-recentes", to: "oversight#recent_sessions", as: :recent_sessions

  # =====================================================================
  # MON PROFIL — THE SIGNED-IN USER'S OWN DETAILS AND PASSWORD
  # ---------------------------------------------------------------------
  # Always the current user, so there is no id in the URL.
  # =====================================================================
  resource :profile, only: [:show, :update], path: "profil" do
    patch :password, on: :member, action: :update_password
  end

  # « Mode clair / Mode sombre » in the « Plus » menu, saved per device.
  resource :theme, only: :update

  # =====================================================================
  # PERSONNEL — THE STAFF LIST AND A PAGE PER STAFF MEMBER
  # ---------------------------------------------------------------------
  # /personnel (managers and above) and /personnel/:id, plus the old edit
  # page, the role change, the activation toggles and the password reset,
  # gated by UserPolicy.
  # =====================================================================
  resources :users, only: [:index, :show, :edit, :update], path: "personnel" do
    member do
      patch :role
      patch :activate
      patch :deactivate
      post :reset_password
    end
  end

  # =====================================================================
  # SESSIONS — BOOKING / CREATION FLOW
  # ---------------------------------------------------------------------
  # Create/Destroy/Edit/Update for session records (the form lives on the
  # booking page, seances/new). Member `row` renders the séance's card;
  # member `group` (DELETE) deletes the séance's whole semi-privé.
  # =====================================================================
  resources :sessions, only: [:create, :destroy, :edit, :update] do
    member do
      get :row
      delete :group, action: :destroy_group
    end
  end

  # =====================================================================
  # CONSULTATIONS — CREATION & LINKING
  # ---------------------------------------------------------------------
  # Create/Destroy/Edit/Update for consultation records (the form lives on
  # the booking page, seances/new?tab=consultation). `row` gives the card back. `index` lists the recent consultations (managers
  # and above). « Lier les consultations » (`associations`) lists
  # those without a service; `association` opens the link form in a card,
  # `associate` saves the link and `disassociate` clears it. `no_purchase`
  # marks it « Aucun achat » and `undo_no_purchase` clears the mark.
  # =====================================================================
  resources :consultations, only: [:index, :create, :destroy, :edit, :update] do
    member do
      get  :row
      get  :association
      patch :associate
      patch :disassociate
      patch :no_purchase
      patch :undo_no_purchase
    end

    collection do
      get :associations
    end
  end

  # =====================================================================
  # BOOKINGS — ALIAS FOR SÉANCES ENTRY POINT
  # ---------------------------------------------------------------------
  # Public-facing path used in the app to open the booking form for a
  # new "séance" (maps to Bookings controller).
  # =====================================================================
  get "seances/new", to: "bookings#new", as: :new_seance
  # One of a semi-privé's other clients on Saisir (a Turbo Frame).
  get "seances/semi-prive/client", to: "bookings#member", as: :semi_prive_member

  # =====================================================================
  # FEUILLE DE TEMPS — ONE STAFF MEMBER'S TIMESHEET
  # ---------------------------------------------------------------------
  # The current user's, or with `?personnel=<user id>` someone else's (who
  # may is TimesheetPolicy's call), for the period in `?periode=` (the
  # current one by default); `?jour=` opens a panel. Behind the `timesheet`
  # feature switch (TimesheetPolicy).
  # =====================================================================
  get "feuille-de-temps", to: "timesheets#show", as: :timesheet
  # « Feuilles de temps » (managers and above, TimesheetPolicy#index?): every
  # staff member's totals for a period.
  get "feuilles-de-temps", to: "timesheets#index", as: :timesheets
  # The old URL of someone's timesheet, kept for bookmarks: a permanent
  # redirect to « Feuille de temps » with `?personnel=`, keeping `periode`
  # and `jour`. It shows nothing itself, so it needs no sign-in.
  get "feuilles-de-temps/personnel/:user_id", as: :staff_timesheet, to: redirect { |path_params, request|
    query = request.query_parameters.slice("periode", "jour").merge("personnel" => path_params[:user_id])
    "/feuille-de-temps?#{query.to_query}"
  }
  # Timesheet statuses (admins, TimesheetPolicy): « Vérifier », « Rouvrir »
  # and « Transmettre » on one timesheet, and « Transmettre » for every
  # Vérifiée one of a period (`?periode=`) on the period page.
  post "feuilles-de-temps/transmettre", to: "timesheets#transmit_period", as: :transmit_period_timesheets
  post "feuilles-de-temps/:id/verifier", to: "timesheets#verify", as: :verify_timesheet
  post "feuilles-de-temps/:id/rouvrir", to: "timesheets#reopen", as: :reopen_timesheet
  post "feuilles-de-temps/:id/transmettre", to: "timesheets#transmit", as: :transmit_timesheet
  # The payroll CSV downloads (admins, TimesheetPolicy#download?).
  get "feuilles-de-temps/telecharger/semaines", to: "timesheet_exports#weekly", as: :weekly_timesheets_csv
  get "feuilles-de-temps/telecharger/periode", to: "timesheet_exports#period", as: :period_timesheets_csv
  # One day's entered hours in one column, saved in place (TimesheetEntriesController).
  patch "feuilles-de-temps/:timesheet_id/heures", to: "timesheet_entries#update", as: :timesheet_entries
  # A super admin's change to a Transmise timesheet (TimesheetTransmittedChangesController).
  post "feuilles-de-temps/:timesheet_id/modification-transmise", to: "timesheet_transmitted_changes#create",
                                                                 as: :timesheet_transmitted_changes
  # Day notes on a timesheet (TimesheetNotePolicy).
  resources :timesheet_notes, only: %i[show create edit update destroy], path: "feuille-de-temps/notes"
  # Hours corrections on a timesheet (TimesheetCorrectionPolicy).
  resources :timesheet_corrections, only: %i[create destroy], path: "feuille-de-temps/corrections"

  # Mes services: the services the signed-in staff member works on.
  get "mes-services", to: "my_services#index", as: :my_services

  # Refreshes the client list for the booking form.
  post "refresh_clients", to: "sessions#refresh_clients", as: :refresh_clients

  # =====================================================================
  # SYNCHRONISATION FLIIP (admins, « Plus » menu)
  # ---------------------------------------------------------------------
  # The hourly and nightly sync jobs' state; POST starts a full sync.
  # =====================================================================
  resource :sync, only: [:show, :create], path: "synchronisation", controller: "syncs"

  # =====================================================================
  # FLIIP SERVICES — DETAIL VIEW & AD-HOC ADJUSTMENTS
  # ---------------------------------------------------------------------
  # Show a single Fliip service. Nested routes manage adjustments that
  # tweak usage counts for that specific service.
  # =====================================================================
  resources :fliip_services, only: [:show] do
    resources :service_usage_adjustments, only: [:show, :create, :edit, :update, :destroy]
  end

  # =====================================================================
  # HEALTHCHECK (PUBLIC)
  # ---------------------------------------------------------------------
  # Minimal endpoint used by uptime monitors or container orchestrators.
  # Does not disclose sensitive information.
  # =====================================================================
  get "up" => "rails/health#show", as: :rails_health_check
end
