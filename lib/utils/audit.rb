module Audit
  @@reset_timestamp = nil

  class << self
    def refresh(entities, type)
      entities.each do |team|
        begin
          Logger.t(INFO_TEAM_STARTING, team.to_i)
          Wowaudit::Client::RETRIEVERS[type.to_sym].retrieve_group(team)
        rescue ApiLimitReachedException
          Logger.t(ERROR_API_LIMIT_REACHED, team.to_i)
          sleep 60
          redo
        rescue Net::ReadTimeout, PG::ConnectionBad => e
          Sentry.capture_exception(e, extra: { team_id: team.to_i, type: type })
          Logger.t(ERROR_DATABASE_CONNECTION, team.to_i)
          sleep 180
          redo
        rescue RBattlenet::Errors::Unauthorized
          Logger.t(ERROR_NO_API_KEY, team.to_i)
        rescue => e
          Sentry.capture_exception(e, extra: { team_id: team.to_i, type: type })
          sleep(180) if e.class == PG::ConnectionBad
          Logger.t(ERROR_TEAM + "#{$!.message}\n#{$!.backtrace.join("\n")}", team.to_i)
        end

        ItemLevels.flush_missing
      end
    end

    def refresh_from_schedule(type)
      current_api_key = nil
      waiting_since = Time.now
      loop do
        worker = Schedule.where(name: "#{`hostname`.strip}-#{type}").first || register_worker(type, 1)

        if ['wcl', 'raiderio'].include?(type) || (worker.api_key && !worker.api_key.expired?)
          waiting_since = nil

          if worker.api_key_id && current_api_key != worker.api_key_id
            Logger.g(INFO_SWITCHING_TOKEN) if current_api_key
            RBattlenet.set_options(token: worker.api_key.token)
            current_api_key = worker.api_key_id
          end

          if worker.schedule
            schedule = Oj.load worker.schedule
            Logger.g(INFO_STARTING_SCHEDULE + "Entities: #{schedule.join(', ')}")

            # Ask for a new schedule
            worker.schedule = nil
            begin
              worker.save_changes
            rescue Sequel::NoExistingObject
              next
            end

          else
            # Schedule own work if no schedule is available
            Logger.g(INFO_NO_SCHEDULE)
            schedule = Scheduler.schedule_work(worker)
            worker.update(updated_at: DateTime.now)
          end

          self.refresh(schedule, worker.type)
          Logger.g(INFO_FINISHED_SCHEDULE)
        else
          puts Logger.g(INFO_NO_TOKEN_AVAILABLE)

          waiting_since ||= Time.now
          if (Time.now - waiting_since) > 15 # seconds
            Sentry.capture_message('Waiting too long for a token...')
            waiting_since = nil
          end

          sleep 3
        end
      end
    end

    def refresh_without_schedule(type, entities = nil)
      RBattlenet.authenticate(client_id: BLIZZARD_CLIENT_ID, client_secret: BLIZZARD_CLIENT_SECRET)

      loop do
        Logger.g(INFO_STARTING_SCHEDULE + "Entities: #{entities.join(', ')}")
        self.refresh(entities, type)

        Logger.g(INFO_FINISHED_SCHEDULE)
      end
    end

    def fetch_occurrences(type)
      zones = type == "wcl" ? 1..2 : 1..8
      schedules = Audit::Schedule.where(type: type).map(&:zone)
      zones.map{ |zone| [zone, schedules.count{ |key| key == zone }] }.to_h
    end

    def register_worker(type, zone)
      Logger.g(INFO_REGISTERED_WORKER)
      Schedule.find_or_create(
        name: "#{`hostname`.strip}-#{type}",
      ) do |schedule|
        schedule.type = type
        schedule.active = true
        schedule.zone = (type.to_s == 'wcl' ? 1 : zone)
        schedule.created_at = DateTime.now
        schedule.updated_at = DateTime.now
      end
    end

    def timestamp
      @@reset_timestamp
    end

    def region
      @@region
    end

    def daily_date
      @daily_date ||= begin
        if DateTime.now.hour < DAILY_RESET[region]
          Date.today - 1
        else
          Date.today
        end
      end
    end

    def first_date_of_current_week
      @@first_day
    end

    def week
      @@week_number
    end

    def previous_week
      @@previous_week_number
    end

    def year
      @@year_number
    end

    def period
      641 + ((@@reset_timestamp + 302400) - 1523372400) / 604799
    end

    def period_from_timestamp(timestamp)
      period - (((@@reset_timestamp + 604799) - timestamp) / 604799)
    end

    def previous_week_year
      @@previous_year_number
    end

    def timestamp=(region)
      # Get the timestamp of the last weekly reset for a region, and set the current week number
      reset_time = DateTime.parse(WEEKLY_RESET[region]['day']) + (HOUR * WEEKLY_RESET[region]['hour'])
      reset_time -= (DateTime.now > reset_time ? 0 : 7)
      @@first_day = reset_time.to_date
      @@reset_timestamp = reset_time.to_time.to_i
      @@week_number = reset_time.cweek.to_s
      @@year_number = reset_time.year.to_s
      @@region = region
      @@previous_week_number = (reset_time.cweek - 1).to_s
      @@keystone_period = 0
      if @@previous_week_number.to_i < 1
        @@previous_year_number = ((reset_time + 7).year - 1).to_s
        @@previous_week_number = Date.new((reset_time + 7).year - 1, 12, 28).cweek.to_s
      else
        @@previous_year_number = @@year_number
      end
    end

    def now
      tz = TZInfo::Timezone.get(TIME_ZONE)
      Time.now.getlocal(tz.current_period.offset.utc_total_offset)
    end

    def verify_details(character, details, realm)
      # Set ids and max item level if not present
      details['team_id'] = character.team_id if !details['team_id'] && defined?(character.team_id)
      details['character_id'] = character.id if !details['character_id']
      details['max_ilvl'] = 0 if !details['max_ilvl']
      details['current_version'] = 0 if !details['current_version']
      details['current_period'] = 0 if !details['current_period']

      # Disable last refresh if not present
      if !details['last_refresh'].is_a? Hash
        details['last_refresh'] = false
      end

      if !details['current_gear'].is_a? Hash
        details['current_gear'] = ITEMS[realm.game_version.to_sym].map { |item| [item, { ilvl: 0 }] }.to_h
      end

      if realm.game_version == 'classic_era' || realm.game_version == 'classic_forever'
        (realm.game_version == 'classic_era' ? CLASSIC_ERA_TIER_ITEMS_BY_SLOT : CLASSIC_FOREVER_TIER_ITEMS_BY_SLOT).each do |tier, slots|
          key = "tier_items_t#{tier}"
          details[key] = slots.keys.map { |slot| [slot, { 'ilvl' => 0 }] }.to_h unless details[key].is_a?(Hash)
        end
      end

      if realm.game_version == 'classic_anniversary'
        TBC_TIER_ITEMS_BY_SLOT.each do |tier, slots|
          key = "tier_items_t#{tier}"
          details[key] = slots.keys.map { |slot| [slot, { 'ilvl' => 0 }] }.to_h unless details[key].is_a?(Hash)
        end
      end

      if realm.game_version == 'classic_progression'
        MOP_TIER_ITEMS_BY_SLOT.each do |tier, slots|
          key = "tier_items_t#{tier}"
          details[key] = slots.keys.map { |slot| [slot, { 'ilvl' => 0 }] }.to_h unless details[key].is_a?(Hash)
        end
      end

      if realm.game_version == 'live'
        # Initialise snapshots if not present
        if !details['snapshots'].is_a? Hash
          details['snapshots'] = {}
        end

        # Initialise Raider.io data if not present
        if !details['raiderio'].is_a? Hash
          details['raiderio'] = {
            'score' => 0,
            'season_highest' => 0,
            'weekly_highest' => 0,
            'period' => 0,
            'top_ten_highest' => [],
          }
        end

        # Initialise Warcraft Logs data if not present
        if !details['warcraftlogs'].is_a? Hash
          details['warcraftlogs'] = { '1' => {}, '3' => {}, '4' => {}, '5' => {} }
        end

        if !details['best_gear'].is_a? Hash
          details['best_gear'] = ITEMS[:live].map { |item| [item, { ilvl: 0 }] }.to_h
        end

        season_key = Audit::Season.current.id.to_s

        details['spark_gear'] = {} unless details['spark_gear'].is_a?(Hash)
        details['tier_items'] = {} unless details['tier_items'].is_a?(Hash)

        # On-the-fly migration from the old flat format into Midnight season 1 (17)
        if details['spark_gear_s1'].is_a?(Hash) && !details['spark_gear'].key?('17')
          details['spark_gear']['17'] = details['spark_gear_s1']
        end
        if details['tier_items_s1'].is_a?(Hash) && !details['tier_items'].key?('17')
          details['tier_items']['17'] = details['tier_items_s1']
        end
        details.delete('spark_gear_s1')
        details.delete('tier_items_s1')

        unless details['spark_gear'][season_key].is_a?(Hash)
          details['spark_gear'][season_key] = ITEMS[:live].map { |item| [item, {}] }.to_h
        end
        unless details['tier_items'][season_key].is_a?(Hash)
          details['tier_items'][season_key] = TIER_ITEMS_BY_SLOT.keys.map { |item| [item, { 'ilvl' => 0, 'difficulty' => '' }] }.to_h
        end

        details['trinket_cache'] = {} unless details['trinket_cache'].is_a?(Hash)
        details['trinket_cache'][season_key] = {} unless details['trinket_cache'][season_key].is_a?(Hash)

        details['catalyst_charges'] = {} unless details['catalyst_charges'].is_a?(Hash)

        details['uncapped_crests'] = {} unless details['uncapped_crests'].is_a?(Hash)
        details['uncapped_crests'][season_key] = {} unless details['uncapped_crests'][season_key].is_a?(Hash)

        if !details['keystones'].is_a? Hash
          details['keystones'] = {}
        end

        if !details['timeline'].is_a? Hash
          details['timeline'] = {}
        end
      end
    end
  end
end
