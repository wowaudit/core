module Audit
  module ClassicForever
    class GearData < Audit::ClassicEra::GearData
      def item_level(equipped_item)
        equipped_item.dig(:level, :value) || ItemLevels.lookup(@realm.game_version, equipped_item[:item][:id]) || 0
      end

      # Random suffixes ("of the Bandit") are listed as bonus ids
      def bonus_ids(equipped_item)
        equipped_item[:bonus_list] || []
      end

      def enchant_slots
        CLASSIC_FOREVER_ENCHANT_SLOTS
      end

      def tier_items_by_slot
        CLASSIC_FOREVER_TIER_ITEMS_BY_SLOT
      end
    end
  end
end
