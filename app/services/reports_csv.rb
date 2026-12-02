require "csv"

# The viewership report as a spreadsheet: a header block saying exactly what was
# counted, the summary, the split by site for a combined audience, then one row per
# event.
class ReportsCsv
  def initialize(query, audience:, summary:, event_stats:, team: nil, site_stats: nil)
    @query = query
    @audience = audience
    @team = team
    @summary = summary
    @event_stats = event_stats
    @site_stats = site_stats
  end

  def filename
    audience = @audience.parameterize.presence || "audience"
    "dsn-viewership-#{@query.start_date.to_date}-to-#{@query.end_date.to_date}-#{audience}.csv"
  end

  def to_csv
    CSV.generate do |csv|
      csv << [ "DAC Sports Network viewership" ]
      csv << [ "Period", "#{@query.start_date.to_date} to #{@query.end_date.to_date}" ]
      csv << [ "Counting", "Viewing that happened in the period, for events of any date" ]
      csv << [ "Audience", @audience ]
      csv << [ "Sport", @query.sport ] if @query.sport
      csv << [ "Team", @team ] if @team
      csv << []
      # Viewing first, then reach: unique visitors and visits count anyone who opened
      # the page, and play rate links the two.
      csv << [ "Unique viewers", @summary[:plays][:viewers] ]
      csv << [ "Plays", @summary[:plays][:plays] ]
      csv << [ "Watch hours", @summary[:watch][:hours].round(1) ]
      csv << [ "Unique visitors", @summary[:total][:users] ]
      csv << [ "Visits", @summary[:total][:views] ]
      csv << [ "Play rate", percent(@summary[:plays][:pct]) ]
      ReportsQuery::EVENT_COLUMNS.each do |key, label|
        csv << [ "#{label} unique visitors", @summary[key.to_sym][:users] ]
        csv << [ "#{label} visits", @summary[key.to_sym][:views] ]
      end
      csv << [ "Watch time counted from", @summary[:watch][:since] ] if @summary[:watch][:since]&.after?(@query.start_date.to_date)
      csv << [ "Play tracking counted from", play_since ] if play_since&.after?(@query.start_date.to_date)
      csv << []
      if @site_stats.present?
        csv << [ "Site", "Live unique visitors", "Live visits", "VOD unique visitors", "VOD visits", "Share of visits" ]
        @site_stats.each { |site| csv << site.values_at(:label, :live_users, :live_views, :vod_users, :vod_views).push("#{site[:share]}%") }
        csv << []
      end
      csv << event_header
      @event_stats.each { |row| csv << event_row(row) }
    end
  end

  private

  def event_header
    [ "Event", "Aired (Central)", "Sport", "Unique viewers", "Plays", "Watch hours", "Peak live", "Unique visitors", "Visits", "Play rate" ] +
      ReportsQuery::EVENT_COLUMNS.values.flat_map { |label| [ "#{label} unique visitors", "#{label} visits" ] }
  end

  def percent(value) = value && "#{value}%"

  def play_since
    return @play_since if defined?(@play_since)

    @play_since = ReportsQuery.play_tracking_since&.to_date
  end

  def event_row(row)
    [ row["title"], row["start_at"]&.in_time_zone("America/Chicago")&.strftime("%Y-%m-%d %H:%M"), row["sport"],
      row["watched_viewers"], row["plays"], (row["watch_minutes"].to_f / 60).round(1), row["live_peak"].to_i,
      row["visitors"], row["total_views"], percent(row["play_rate"]) ] +
      ReportsQuery::EVENT_COLUMNS.keys.flat_map { |key| [ row["#{key}_viewers"].to_i, row["#{key}_views"].to_i ] }
  end
end
