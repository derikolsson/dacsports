require "csv"

# The viewership report as a spreadsheet: a header block saying exactly what was
# counted, the summary, then one row per event.
class ReportsCsv
  def initialize(query, audience:, summary:, event_stats:, team: nil)
    @query = query
    @audience = audience
    @team = team
    @summary = summary
    @event_stats = event_stats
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
      csv << [ "", "Users", "Views" ]
      # Reach that actually watched leads; the rest count anyone who opened the page.
      csv << [ "Watched (pressed play)", @summary[:plays][:viewers], @summary[:plays][:plays] ]
      csv << [ "Live", @summary[:live][:users], @summary[:live][:views] ]
      csv << [ "VOD", @summary[:vod][:users], @summary[:vod][:views] ]
      csv << [ "Total", @summary[:total][:users], @summary[:total][:views] ]
      csv << [ "Watch hours (Mux Data)", @summary[:watch][:hours].round(1) ]
      csv << [ "Watch time counted from", @summary[:watch][:since] ] if @summary[:watch][:since]&.after?(@query.start_date.to_date)
      csv << [ "Play tracking counted from", play_since ] if play_since&.after?(@query.start_date.to_date)
      csv << []
      csv << event_header
      @event_stats.each { |row| csv << event_row(row) }
    end
  end

  private

  def event_header
    [ "Event", "Aired (Central)", "Sport", "Viewers who watched", "Watch hours", "Peak live (at once)", "Total views", "Play rate" ] +
      ReportsQuery::EVENT_COLUMNS.values.flat_map { |label| [ "#{label} viewers", "#{label} views" ] }
  end

  def play_since
    return @play_since if defined?(@play_since)

    @play_since = ReportsQuery.play_tracking_since&.to_date
  end

  # Plays out of the views that could record one. Blank when none could, so an
  # event viewed only before play tracking doesn't read as 0%.
  def play_rate(row)
    tracked = row["play_tracked_views"].to_i
    "#{(row["plays"].to_i * 100.0 / tracked).round}%" if tracked.positive?
  end

  # Distinct visitors who pressed play. Blank, like the play rate, when no view in the
  # window could record a play.
  def watched_viewers(row)
    row["watched_viewers"].to_i if row["play_tracked_views"].to_i.positive?
  end

  def event_row(row)
    [ row["title"], row["start_at"]&.in_time_zone("America/Chicago")&.strftime("%Y-%m-%d %H:%M"), row["sport"], watched_viewers(row),
      (row["watch_minutes"].to_f / 60).round(1), row["live_peak"].to_i, row["live_views"].to_i + row["vod_views"].to_i, play_rate(row) ] +
      ReportsQuery::EVENT_COLUMNS.keys.flat_map { |key| [ row["#{key}_viewers"].to_i, row["#{key}_views"].to_i ] }
  end
end
