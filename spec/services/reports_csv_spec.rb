require 'rails_helper'

RSpec.describe ReportsCsv do
  let(:event) { create(:event, :replay_available, title: "Spring Final", sport: "Women's Soccer", start_at: 3.days.ago) }
  let(:query) { ReportsQuery.new(start_date: Date.new(2026, 9, 1), end_date: Date.current) }
  let(:csv) do
    described_class.new(query, audience: "dacsports.net",
                               summary: query.summary_stats, event_stats: query.per_event_stats)
  end
  let(:rows) { CSV.parse(csv.to_csv) }

  before do
    create(:event_visit, :vod, event: event, started_at: 1.day.ago)
    MuxDailyStat.create!(day: 1.day.ago.to_date, video_id: event.slug, event_id: event.id, audience: "dsn",
                         stream_type: "vod", views: 1, unique_viewers: 1, watch_time_ms: 30 * 60_000)
  end

  it 'says what was counted before any numbers' do
    expect(rows[1..3]).to eq([
      [ "Period", "2026-09-01 to #{Date.current}" ],
      [ "Counting", "Viewing that happened in the period, for events of any date" ],
      [ "Audience", "dacsports.net" ]
    ])
  end

  it 'includes the summary and one row per event' do
    expect(rows).to include([ "VOD unique visitors", "1" ], [ "VOD visits", "1" ], [ "Unique visitors", "1" ], [ "Visits", "1" ])
    expect(rows.last).to eq([ "Spring Final", event.start_at.in_time_zone("America/Chicago").strftime("%Y-%m-%d %H:%M"),
                              "Women's Soccer", nil, nil, "0.5", "0", "1", "1", nil, "0", "0", "1", "1" ])
  end

  it 'leaves out the play tracking note when every view in the window was tracked' do
    expect(rows.map(&:first)).not_to include("Play tracking counted from")
  end

  context 'when play tracking began inside the window' do
    before do
      create(:event_visit, :vod, event: event, started_at: 1.day.ago, first_played_at: 1.day.ago)
    end

    it 'leads with who watched and says when tracking began' do
      expect(rows).to include([ "Play tracking counted from", 1.day.ago.to_date.to_s ],
                              [ "Unique viewers", "1" ], [ "Plays", "1" ], [ "Play rate", "50%" ])
      expect(rows.last.values_at(3, 4, 9)).to eq([ "1", "1", "50%" ])
    end
  end

  context 'for a combined audience' do
    let(:csv) do
      described_class.new(query, audience: "All sources", summary: query.summary_stats, event_stats: query.per_event_stats,
                                 site_stats: [ { label: "dacsports.net", live_users: 0, live_views: 0, vod_users: 1, vod_views: 1, share: 100.0 } ])
    end

    it 'splits the figures by site before the events' do
      expect(rows).to include([ "Site", "Live unique visitors", "Live visits", "VOD unique visitors", "VOD visits", "Share of visits" ],
                              [ "dacsports.net", "0", "0", "1", "1", "100.0%" ])
      expect(rows.last.first).to eq("Spring Final")
    end
  end

  it 'names the file after the period and audience' do
    expect(csv.filename).to eq("dsn-viewership-2026-09-01-to-#{Date.current}-dacsports-net.csv")
  end
end
