require 'rails_helper'

RSpec.describe "Internal::Reports", type: :request do
  before { sign_in_as create(:user, :admin) }

  # The case that read zero: a partner page featuring a game months after it was played.
  it "shows a partner's replay views of an old event" do
    event = create(:event, :replay_available, title: "District Championship", start_at: 100.days.ago)
    create(:event_visit, :vod, :embedded, event: event, started_at: 1.day.ago)

    get internal_reports_path(start_date: 120.days.ago.to_date, end_date: Date.current,
                              source: "embed:https://northlake.example.edu")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("District Championship")
    expect(response.body).to include("0 within 30 days of the event")
    expect(response.body).to match(%r{vod group-start">1</td>})
  end

  it "counts this period's replays of older events, and says so" do
    event = create(:event, :replay_available, title: "Spring Final", start_at: 100.days.ago)
    create(:event_visit, :vod, event: event, started_at: 1.day.ago)

    get internal_reports_path

    expect(response.body).to include("Spring Final", "including replays of events that aired earlier")
  end

  it "totals the per-event table" do
    2.times do |i|
      event = create(:event, :replay_available, title: "Game #{i}", start_at: 3.days.ago)
      create(:event_visit, :vod, event: event, started_at: 1.day.ago)
    end

    get internal_reports_path

    expect(response.body).to include("Total of 2 events")
    expect(response.body).to match(%r{<td class="text-end vod">2</td>})
  end

  it "compares the summary with the previous period" do
    event = create(:event, :replay_available, start_at: 60.days.ago)
    create(:event_visit, :vod, event: event, started_at: 40.days.ago)
    2.times { create(:event_visit, :vod, event: event, started_at: 1.day.ago) }

    get internal_reports_path

    expect(response.body).to include("▲ 100%")
  end

  it "exports the report as CSV" do
    event = create(:event, :replay_available, title: "Spring Final", start_at: 3.days.ago)
    create(:event_visit, :vod, event: event, started_at: 1.day.ago)

    get internal_reports_path(format: :csv)

    expect(response.media_type).to eq("text/csv")
    expect(response.headers["Content-Disposition"]).to include("dsn-viewership-")
    expect(response.body).to include("Spring Final")
  end

  it "narrows to a team and keeps that on the preset links" do
    team = create(:team, name: "Brookhaven")
    ours = create(:event, :replay_available, title: "Bears Home Game", start_at: 3.days.ago)
    ours.event_teams.create!(team: team)
    create(:event_visit, :vod, event: ours, started_at: 1.day.ago)
    theirs = create(:event, :replay_available, title: "Someone Else", start_at: 3.days.ago)
    create(:event_visit, :vod, event: theirs, started_at: 1.day.ago)

    get internal_reports_path(team_id: team.id)

    expect(response.body).to include("Bears Home Game", "Only Brookhaven events.")
    expect(response.body).not_to include("Someone Else")
    expect(response.body).to include("team_id=#{team.id}")
  end

  it "counts a viewer once in the per-event totals, however many events they watched" do
    session = create(:session)
    2.times do |i|
      event = create(:event, :replay_available, title: "Game #{i}", start_at: 3.days.ago)
      create(:event_visit, :vod, event: event, session: session, started_at: 1.day.ago)
    end

    get internal_reports_path

    expect(response.body).to match(%r{<td class="text-end vod group-start">1</td>\s*<td class="text-end vod">2</td>\s*</tr>\s*</tfoot>})
  end

  it "sorts by play rate rather than by how many plays there were" do
    small = create(:event, :replay_available, title: "Small Game", start_at: 3.days.ago)
    big = create(:event, :replay_available, title: "Big Game", start_at: 3.days.ago)
    create(:event_visit, :vod, event: small, started_at: 1.day.ago, first_played_at: 1.day.ago)
    2.times { create(:event_visit, :vod, event: big, started_at: 1.day.ago, first_played_at: 1.day.ago) }
    2.times { create(:event_visit, :vod, event: big, started_at: 1.day.ago) }

    get internal_reports_path(sort: "play_rate", direction: "desc")

    expect(response.body.index("Small Game")).to be < response.body.index("Big Game")

    get internal_reports_path(sort: "play_rate", direction: "asc")
    expect(response.body.index("Big Game")).to be < response.body.index("Small Game")
  end

  describe "play tracking callout" do
    before do
      event = create(:event, :replay_available, start_at: 3.days.ago)
      create(:event_visit, :vod, event: event, started_at: 2.days.ago, first_played_at: 2.days.ago)
    end

    it "warns when the period starts before plays were counted" do
      get internal_reports_path(start_date: 10.days.ago.to_date, end_date: Date.current)

      expect(response.body).to include("Plays are only counted from #{2.days.ago.strftime("%b %-d, %Y")}.")
    end

    it "stays quiet when every view in the period could record a play" do
      get internal_reports_path(start_date: 1.day.ago.to_date, end_date: Date.current)

      expect(response.body).not_to include("Plays are only counted from")
    end
  end

  it "sorts the per-event table by a column" do
    quiet = create(:event, :replay_available, title: "Quiet Game", start_at: 5.days.ago)
    busy = create(:event, :replay_available, title: "Busy Game", start_at: 4.days.ago)
    create(:event_visit, :vod, event: quiet, started_at: 1.day.ago)
    2.times { create(:event_visit, :vod, event: busy, started_at: 1.day.ago) }

    get internal_reports_path(sort: "vod_views", direction: "desc")
    expect(response.body).to include('data-controller="table-sort"', "data-sort-values=")
    expect(response.body.index("Busy Game")).to be < response.body.index("Quiet Game")

    # By default, and for an unknown column, the most recently aired come first.
    get internal_reports_path
    expect(response.body.index("Busy Game")).to be < response.body.index("Quiet Game")
    get internal_reports_path(sort: "DROP TABLE")
    expect(response.body.index("Busy Game")).to be < response.body.index("Quiet Game")

    get internal_reports_path(sort: "title")
    expect(response.body.index("Busy Game")).to be < response.body.index("Quiet Game")
    get internal_reports_path(sort: "start_at", direction: "asc")
    expect(response.body.index("Quiet Game")).to be < response.body.index("Busy Game")
  end

  it "compares partner sites when showing all partners" do
    event = create(:event, :replay_available, start_at: 3.days.ago)
    create(:event_visit, :vod, :embedded, event: event, started_at: 1.day.ago)

    get internal_reports_path(source: "partners")

    expect(response.body).to include("By Partner Site", "https://northlake.example.edu", "100.0%")
  end

  it "counts every source unless an audience is chosen" do
    event = create(:event, :replay_available, start_at: 3.days.ago)
    create(:event_visit, :vod, event: event, started_at: 1.day.ago)
    create(:event_visit, :vod, :embedded, event: event, started_at: 1.day.ago)

    get internal_reports_path(format: :csv)
    expect(CSV.parse(response.body)).to include([ "Audience", "All sources" ], [ "Visits", "2" ])

    get internal_reports_path(format: :csv, source: "dsn")
    expect(CSV.parse(response.body)).to include([ "Audience", "dacsports.net" ], [ "Visits", "1" ])
  end

  it "exports every source together, split by site" do
    event = create(:event, :replay_available, title: "Spring Final", start_at: 3.days.ago)
    create(:event_visit, :vod, event: event, started_at: 1.day.ago)
    create(:event_visit, :vod, :embedded, event: event, started_at: 1.day.ago)

    get internal_reports_path(format: :csv, source: "all")

    rows = CSV.parse(response.body)
    expect(rows).to include([ "Audience", "All sources" ], [ "Unique visitors", "2" ], [ "Visits", "2" ])
    expect(rows.map(&:first)).to include("dacsports.net", "https://northlake.example.edu")
    expect(response.headers["Content-Disposition"]).to include("all-sources.csv")
  end

  describe "watch time" do
    let(:event) { create(:event, :replay_available, start_at: 90.days.ago) }

    def watched(days_ago, hours)
      MuxDailyStat.create!(day: days_ago.days.ago.to_date, video_id: event.slug, event_id: event.id, audience: "dsn",
                           stream_type: "vod", views: 1, unique_viewers: 1, watch_time_ms: hours * 3_600_000)
    end

    it "compares hours with the previous period's hours" do
      watched(80, 0)
      watched(40, 2)
      watched(2, 3)

      get internal_reports_path

      expect(response.body).to include("3.0 hours", "vs 2.0 previous period")
    end

    # Before Mux Data starts there's nothing to compare against, and the jump would
    # read as growth.
    it "doesn't compare against a period from before Mux Data starts" do
      watched(2, 3)

      get internal_reports_path

      expect(response.body).to include("3.0 hours", "Counted from #{2.days.ago.to_date.strftime("%b %-d, %Y")}, the earliest Mux Data we have.")
      expect(response.body).not_to include("vs 0.0 previous period")
    end
  end

  it "ranks countries" do
    MuxDailyCountry.create!(day: 1.day.ago.to_date, audience: "dsn", country_code: "US", views: 4, watch_time_ms: 0)

    get internal_reports_path

    expect(response.body).to include("Top Countries", "🇺🇸 United States")
  end

  it "lists partner pages, escaping what the partner page supplied" do
    event = create(:event, :replay_available, start_at: 3.days.ago)
    create(:event_visit, :vod, :embedded, event: event, started_at: 1.day.ago,
                                          page_url: "https://northlake.example.edu/live", page_title: "<b>Live</b>")

    get internal_reports_path(source: "partners")

    expect(response.body).to include("Top Partner Pages", "&lt;b&gt;Live&lt;/b&gt;")
  end
end
