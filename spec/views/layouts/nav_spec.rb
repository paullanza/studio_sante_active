require "rails_helper"

RSpec.describe "layouts/_nav", type: :view do
  def render_nav_for(user)
    without_partial_double_verification do
      allow(view).to receive(:current_user).and_return(user)
      allow(view).to receive(:policy) { |record| Pundit.policy!(user, record) }
    end
    render partial: "layouts/nav"
    Nokogiri::HTML.fragment(rendered)
  end

  def plus_items(html)
    html.css(".nav-more__item").map { |item| item.text.strip.presence || item["value"] }
  end

  it "shows the five tabs" do
    html = render_nav_for(create(:user))

    expect(html.css(".top-nav__inner > .nav-tab, .nav-more > summary").map(&:text).map(&:strip))
      .to eq([ "Dashboard", "Clients", "Saisir", "Mes services", "Plus" ])
  end

  it "links « Mes services » to the Mes services page" do
    tab = render_nav_for(create(:user)).css(".top-nav__inner > .nav-tab").find { |t| t.text.strip == "Mes services" }

    expect(tab["href"]).to eq(my_services_path)
  end

  context "with « Feuille de temps »" do
    it "replaces « Mes services » with it for an employee once the timesheet switch is on" do
      FeatureSwitch.turn_on!(:timesheet)
      html = render_nav_for(create(:user))

      expect(html.css(".top-nav__inner > .nav-tab, .nav-more > summary").map(&:text).map(&:strip))
        .to eq([ "Dashboard", "Clients", "Saisir", "Feuille de temps", "Plus" ])
      expect(html.at_css(".top-nav__inner > .nav-tab[href='#{timesheet_path}']")).to be_present
      expect(plus_items(html)).to eq([ "Mon profil", "Mes services", "Mode clair", "Mode sombre", "Se déconnecter" ])
      expect(html.at_css(".nav-more__item[href='#{my_services_path}']")).to be_present
    end

    it "shows it to an admin with the switch off" do
      html = render_nav_for(create(:user, :admin))

      expect(html.css(".top-nav__inner > .nav-tab").map(&:text).map(&:strip)).to include("Feuille de temps")
      expect(html.css(".top-nav__inner > .nav-tab").map(&:text).map(&:strip)).not_to include("Mes services")
    end

    it "marks « Plus » active on Mes services" do
      FeatureSwitch.turn_on!(:timesheet)
      view.content_for(:nav_section, "mes_services")

      expect(render_nav_for(create(:user)).at_css(".nav-more > summary")["class"].split).to include("is-active")
    end
  end

  it "gives an employee only their profile and sign out" do
    expect(plus_items(render_nav_for(create(:user)))).to eq([ "Mon profil", "Mode clair", "Mode sombre", "Se déconnecter" ])
  end

  it "adds Personnel, Consultations, consultation linking, Échéances and Séances récentes for a manager" do
    expect(plus_items(render_nav_for(create(:user, :manager))))
      .to eq([ "Mon profil", "Personnel", "Consultations", "Lier les consultations", "Échéances", "Séances récentes", "Mode clair", "Mode sombre", "Se déconnecter" ])
  end

  it "adds the admin pages for an admin and the super admin" do
    expected = [ "Mon profil", "Mes services", "Feuilles de temps", "Confirmations",
                 "Personnel", "Consultations", "Lier les consultations", "Échéances", "Séances récentes", "Allocations", "Synchronisation Fliip", "Mode clair", "Mode sombre", "Se déconnecter" ]

    expect(plus_items(render_nav_for(create(:user, :admin)))).to eq(expected)
    expect(plus_items(render_nav_for(create(:user, :super_admin)))).to eq(expected)
  end

  it "adds « Feuilles de temps » for a manager once timesheet_transmission is on" do
    FeatureSwitch.turn_on!(:timesheet)
    FeatureSwitch.turn_on!(:timesheet_transmission)

    expect(plus_items(render_nav_for(create(:user, :manager)))).to include("Feuilles de temps")
    expect(plus_items(render_nav_for(create(:user)))).not_to include("Feuilles de temps")
  end

  it "signs out with a DELETE form" do
    form = render_nav_for(create(:user)).at_css("form.nav-more__form:has(.nav-more__item--signout)")

    expect(form.at_css("input[name=_method]")["value"]).to eq("delete")
  end

  it "switches light or dark with a full-reload PATCH form" do
    form = render_nav_for(create(:user)).at_css("form.nav-more__form:has(.theme-switch)")

    expect(form["action"]).to eq(theme_path)
    expect(form["data-turbo"]).to eq("false")
    expect(form.css("button.theme-switch").map { |b| b["value"] }).to eq(%w[light dark])
  end

  it "marks the declared section's tab active" do
    view.content_for(:nav_section, "plus")
    summary = render_nav_for(create(:user)).at_css(".nav-more > summary")

    expect(summary["class"].split).to include("is-active")
  end
end
