module Wowaudit
  module Results
    class Base
      attr_accessor :output, :character, :details, :response

      def initialize(character, response, commit_changes = true)
        @output = []
        @commit_changes = commit_changes
        @character = character
        @details = character.details
        @response = response
      end

      def metadata
        {
          _key: @character.id.to_s,
          character_id: @character.id,
          timestamp: (last_refresh_data || {})['blizzard_last_modified'],
          max_ilvl: @details['max_ilvl'],
          current_period: @details['current_period'],
          current_version: @details['current_version'],
          last_refresh: last_refresh_data,
          current_gear: @details['current_gear'],
        }.merge(@character.realm.game_version == 'live' ? {
          best_gear: @details['best_gear'],
          spark_gear: @details['spark_gear'],
          keystones: @details['keystones'],
          snapshots: @details["snapshots"],
          warcraftlogs: @details["warcraftlogs"],
          recent_reports: @details["recent_reports"],
          raiderio: @details["raiderio"],
          tier_items: @details['tier_items'],
          trinket_cache: @details['trinket_cache'],
          catalyst_charges: @details['catalyst_charges'],
          uncapped_crests: @details['uncapped_crests'],
          timeline: @details["timeline"],
        } : {}).merge({
          talents: @details['talents'],
          talent_string: @details['talent_string'],
          glyphs: @details['glyphs'],
          known_recipes_digest: @details['known_recipes_digest'],
        }.compact).merge(tier_items_metadata)
      end

      def tier_items_metadata
        tiers_by_slot = case @character.realm.game_version
        when 'classic_era' then CLASSIC_ERA_TIER_ITEMS_BY_SLOT
        when 'classic_forever' then CLASSIC_FOREVER_TIER_ITEMS_BY_SLOT
        when 'classic_anniversary' then TBC_TIER_ITEMS_BY_SLOT
        when 'classic_progression' then MOP_TIER_ITEMS_BY_SLOT
        end

        return {} unless tiers_by_slot

        tiers_by_slot.keys.each_with_object({}) do |tier, result|
          key = "tier_items_t#{tier}"
          result[key.to_sym] = @details[key]
        end
      end
    end
  end
end
