module Wowaudit
  module Results
    class Blizzard < Base
      attr_accessor :data, :gems, :ilvl, :changed, :stat_info, :delve_info, :prey_info, :derived_spec_id

      def initialize(character, response, commit_changes = true, skipped = false)
        super(character, response, commit_changes)

        @skipped = skipped
        @data = @character.details['last_refresh'].is_a?(Hash) ? @character.details['last_refresh'].dup : {}
        @gems = []
        @ilvl = 0.0
        @stat_info = TRACKED_STATS.values.map { |stat| [stat, { gear: 0, enchantments: 0 }] }.to_h
        @delve_info = { total: 0, tier_1: 0, tier_2: 0, tier_3: 0, tier_4: 0, tier_5: 0, tier_6: 0, tier_7: 0, tier_8: 0, tier_9: 0, tier_10: 0, tier_11: 0 }
        @prey_info = { normal: 0, hard: 0, nightmare: 0, world_quests: 0 }

        # Populate identifying data regardless of response
        @data['realm_slug'] = character.realm.slug

        raise Wowaudit::Exception::ApiLimitReached if check_api_limit_reached

        if @skipped
          update_field(@character, :status, 'tracking')

          Audit::Data.process(self, @response, true, @character.realm, @character)
          HEADER[@character.realm.game_version.to_sym].each { |value| @output << (@data[value] || 0) }
          store_metadata
        elsif check_character_api_status && !@character.marked_for_deletion_at && check_data_completeness
          update_field(@character, :status, 'tracking')
          update_field(@character, :last_status_code, 200)

          if @commit_changes
            update_field(@character, :refreshed_at, DateTime.now)
          end

          Audit::Data.process(self, @response, false, @character.realm, @character)
          HEADER[@character.realm.game_version.to_sym].each { |value| @output << (@data[value] || 0) }
          store_metadata
        else
          timeouts = @response[:status_codes].values.select { |status| status[:timeout] }.size
          http_code = @response[:status_codes].values.map { |status| status[:code] }.max

          code = http_code >= 400 ? http_code : timeouts.zero? ? 0 : 408
          update_field(@character, :status, code >= 500 ? 'temporarily_unavailable' : 'unavailable')
          update_field(@character, :last_status_code, code)
          update_field(@character, :refresh_failed_at, DateTime.now)
          raise Wowaudit::Exception::CharacterUnavailable.new(code)
        end
      end

      # Tab visibility should be handled at a later moment, when generating the JSON.
      # Since we now refresh from the character's perspective, not the team membership.
      def team_rank
        nil
      end

      def last_refresh_data
        return {} if @output.empty?

        [HEADER[@character.realm.game_version.to_sym], @output].transpose.to_h
      end

      def update_snapshots
        if @character.realm.game_version == 'live' && @output.any?
          current_week = @character.details['snapshots'][Audit.period.to_s] || {}

          @character.details['snapshots'][Audit.period.to_s] = current_week.merge({ 'vault' => 9.times.map do |i|
            [(i + 1).to_s, last_refresh_data["great_vault_slot_#{i + 1}"] || @data["great_vault_slot_#{i + 1}"]]
          end.to_h })

          unless @skipped
            @character.details['snapshots'][Audit.period.to_s]['wqs'] ||= @data['wqs_done_total']
            @character.details['snapshots'][Audit.period.to_s]['heroic_dungeons'] ||= @data['season_heroic_dungeons']
            @character.details['snapshots'][Audit.period.to_s]['regular_mythic_dungeons'] = [@character.details['snapshots'][Audit.period.to_s]['regular_mythic_dungeons'], @data['week_regular_mythic_dungeons']].compact.max
            @character.details['snapshots'][Audit.period.to_s]['delve_info'] ||= @delve_info
            @character.details['snapshots'][Audit.period.to_s]['prey_info'] ||= @prey_info
          end
        end

        unless @skipped
          @character.details['current_version'] = CURRENT_VERSION[@character.realm.game_version.to_sym]
          @character.details['current_period'] = Audit.period
        end
      end

      private

      def check_character_api_status
        # Keep checking, since the character may have reached the minimum level in the meantime
        if below_minimum_api_level? && @response.dig(:status_codes, :itself, :code) == 404
          if @character.gdpr_status == 'does_not_exist'
            update_field(@character, :gdpr_status, 'exists')
            update_field(@character, :marked_for_deletion_at, nil)
          end
          return false
        end

        if gdpr_deletion? && @character.gdpr_status == 'exists'
          update_field(@character, :gdpr_status, Wowaudit.failure_status)
          update_field(@character, :marked_for_deletion_at, DateTime.now)
          return false
        elsif !gdpr_deletion? && @character.gdpr_status != 'exists'
          update_field(@character, :gdpr_status, 'exists')
          update_field(@character, :marked_for_deletion_at, nil)
          return true
        end

        initial_request = @response[:status_codes][:itself] || @response[:status_codes][:status]
        initial_request[:code] == 200 && @response.class == RBattlenet::HashResult
      end

      def gdpr_deletion?
        return true if @response.dig(:status_codes, :itself, :code) == 404
        return true if @response.dig(:status, :is_valid) == false

        profile_id = "#{response_realm_id}-#{@response[:id]}"
        if @character.profile_id != profile_id && @response[:id].present?
          if recreated_character?
            create_newly_found_character(profile_id)
            return true
          else
            # In practice this only happens when a character performs a faction change. The profile ID also
            # changes with a realm transfer, but in that case the API will not return the new character
            # (since it's on a different realm).
            klass = Wowaudit.character_class || Audit::Character
            existing = klass.where(profile_id: profile_id).first
            if existing && existing.id != @character.id
              # Another record already owns the new profile ID, so reassigning would violate the
              # unique constraint. Treat the current character as gone instead.
              return true
            end

            update_field(@character, :profile_id, profile_id)
          end
        end

        false
      end

      def below_minimum_api_level?
        @character.level.present? && @character.level < MINIMUM_API_CHARACTER_LEVEL
      end

      def recreated_character?
        game_version = @character.realm.game_version.to_s

        if GAME_VERSIONS_WITH_RULESETS.include?(game_version)
          # A ruleset change keeps the Blizzard id, while a deleted and recreated character gets a new one.
          # Characters that were added before the API existed have no Blizzard id yet.
          !@character.profile_id.to_s.start_with?('manual-') && @character.profile_id.to_s.split('-').last != @response[:id].to_s
        elsif GAME_VERSIONS_WITHOUT_ACHIEVEMENTS.include?(game_version)
          true
        else
          new_achievement_uid && @character.achievement_uid != new_achievement_uid
        end
      end

      # Characters of game versions with rulesets have no realm, their ruleset decides which of our realms they belong to
      def response_realm_id
        return @response.dig(:realm, :id) unless GAME_VERSIONS_WITH_RULESETS.include?(@character.realm.game_version.to_s)

        Audit::Realm.for_ruleset(@character.realm.region, @response.dig(:ruleset, :id))&.id
      end

      def create_newly_found_character(profile_id)
        klass = Wowaudit.character_class || Audit::Character
        (klass.where(profile_id: profile_id).first || klass.new(profile_id: profile_id)).tap do |new_character|
          now = DateTime.now
          new_character.game_version = @character.realm.game_version
          new_character.realm_id = response_realm_id
          new_character.created_at ||= now
          new_character.updated_at = now
          store_metadata(new_character)
          new_character.save
        end
      end

      def check_data_completeness
        return false if @response.dig(:name).blank?
        return false unless @response[:equipment] && @response[:equipment][:equipped_items]

        unless GAME_VERSIONS_WITHOUT_ACHIEVEMENTS.include?(@character.realm.game_version.to_s)
          return false unless @response[:achievements]&.is_a? Array
        end

        true
      end

      def new_achievement_uid
        # These game versions have no stable identification achievements. Forever's
        # response would collapse to the class id and loosen transfer checks.
        return if GAME_VERSIONS_WITHOUT_ACHIEVEMENTS.include?(@character.realm.game_version.to_s)
        return unless @response[:achievements]&.is_a? Array

        @achievements = @response[:achievements].group_by{ |ach| ach[:id] }.transform_values(&:first)
        uid = CHARACTER_IDENTIFICATION_IDS.sum do |achievement_id|
          @achievements[achievement_id]&.dig(:completed_timestamp) || 0
        end + @response.dig(:character_class, :id)

        uid.to_s
      end

      def new_user_achievement_uid
        return unless @achievements

        uid = USER_IDENTIFICATION_IDS.sum do |achievement_id|
          @achievements[achievement_id]&.dig(:completed_timestamp) || 0
        end

        uid.zero? ? nil : uid.to_s
      end

      def check_api_limit_reached
        @response[:status_codes].values.any? { |status| status[:code] == 429 }
      end

      def store_metadata(target = @character)
        with_rulesets = GAME_VERSIONS_WITH_RULESETS.include?(@character.realm.game_version.to_s)
        # Guild members always share the guild's ruleset
        guild_realm_id = with_rulesets ? response_realm_id : @response.dig(:guild, :realm, :id)

        update_field(target, :guild_profile_id, ("#{guild_realm_id}-#{@response.dig(:guild, :id)}" if @response.dig(:guild)))
        update_field(target, :realm_id, response_realm_id) if response_realm_id
        update_field(target, :race_id, @response.dig(:race, :id))
        update_field(target, :faction_id, FACTIONS.invert[@response.dig(:faction, :name)])
        update_field(target, :name, @response.dig(:name))
        update_field(target, :class_id, @response.dig(:character_class, :id))
        # Ruleset, era, and anniversary spec ids are talent-tree ids, so the spec is derived from the talents.
        if DERIVED_SPEC_GAME_VERSIONS.include?(@character.realm.game_version.to_s)
          update_field(target, :current_spec_id, @derived_spec_id) if @derived_spec_id
        else
          # "Initial" (1449) and 0 are Blizzard's placeholder before a specialization is chosen.
          active = @response[:active_spec]
          spec_id = active&.dig(:id).to_i
          if active && (spec_id <= 0 || active[:name].to_s.casecmp?('initial'))
            update_field(target, :current_spec_id, nil)
          elsif spec_id.positive?
            update_field(target, :current_spec_id, spec_id)
          end
        end

        update_field(target, :level, @response[:level])
        store_media(target)

        update_field(target, :achievement_uid, new_achievement_uid) if new_achievement_uid

        if target.user_achievement_uid.blank? && (user_uid = new_user_achievement_uid)
          update_field(target, :user_achievement_uid, user_uid)
        end

        update_snapshots

        if @commit_changes
          Wowaudit::Metadata.store(self)
        end
      end

      def store_media(target)
        assets = @response.dig(:media, :assets)
        return unless assets.is_a?(Array)

        asset = assets.find { |item| item[:key] == "avatar" } || assets.first
        prefix, zone = self.class.media_location(asset&.dig(:value))
        return unless zone

        update_field(target, :media_zone, zone)
        update_field(target, :media_prefix, prefix)
      end

      # Newer renders are .../character/<prefix>/<zone>/<id>-avatar.jpg.
      # The prefix is a per-character directory; the zone is still id % 256.
      def self.media_location(url)
        parts = url.to_s.split("/")
        zone = parts[-2]
        return unless zone.to_s.match?(/\A\d+\z/)

        prefix = parts[-3].to_s
        prefix = prefix.match?(/\A\d+\z/) ? prefix.to_i : nil
        [prefix, zone.to_i]
      end

      def update_field(entity, field, value)
        if Wowaudit.can_update_field?(entity, field) && entity.send(field) != value
          entity.send("#{field}=", value)
          @changed = true
        end
      end
    end
  end
end
