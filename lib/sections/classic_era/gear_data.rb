module Audit
  module ClassicEra
    class GearData < Data
      def add
        # Check equipped gear
        items_equipped = 0

        # Wipe current gear (it will be repopulated)
        @character.details['current_gear'] = {}

        # Quickfix to not have a 0 returned, which messes up the spreadsheet
        @character.data["off_hand_enchant_quality"] = ''
        @character.data["off_hand_enchant_name"] = ''
        @character.data["ranged_enchant_quality"] = ''
        @character.data["ranged_enchant_name"] = ''
        tier_statuses = tier_items_by_slot.keys.to_h { |tier| [tier, 0] }
        tier_finger_counted = false

        ITEMS[@realm.game_version.to_sym].each do |item|
          begin
            equipped_item = @data[:equipment][:equipped_items].lazy.select{ |eq_item| eq_item[:slot][:type] == item.upcase }.first
            items_equipped += 1 if equipped_item

            if CLASSIC_ERA_LEGENDARIES.keys.include?(equipped_item[:item][:id].to_i)
              key = "legendary_#{CLASSIC_ERA_LEGENDARIES[equipped_item[:item][:id].to_i]}"
              @character.details[key] = true
            end

            @character.details['current_gear'][item] = {
              'ilvl' => item_level(equipped_item),
              'id' => equipped_item[:item][:id],
              'bonus_ids' => bonus_ids(equipped_item),
              'name' => equipped_item[:name],
              'enchant' => check_enchant(item, equipped_item),
              'sockets' => [],
              'quality' => QUALITIES[equipped_item[:quality][:type].to_sym],
            }
            if item == 'main_hand'
              @character.details['current_gear'][item]['two_handed'] = equipped_item.dig(:inventory_type, :type) == 'TWOHWEAPON'
            end

            @character.ilvl += item_level(equipped_item)

            tier_items_by_slot.each do |tier, slots|
              generic_item = item.split('_').first
              if slots.keys.include? generic_item
                if slots.values.flatten.include?(equipped_item[:item][:id].to_i)
                  @character.details["tier_#{tier}_#{generic_item}"] = true
                  (@character.details["tier_items_t#{tier}"] ||= {})[generic_item] = {
                    'ilvl' => @character.details['current_gear'][item]['ilvl']
                  }
                end

                # Only count the tier 3 ring for one of the finger slots at most
                tier_statuses[tier] += @character.details["tier_#{tier}_#{generic_item}"] && (!tier_finger_counted || generic_item != 'finger') ? 1 : 0
                tier_finger_counted = generic_item == 'finger' && @character.details["tier_#{tier}_#{generic_item}"]

                @character.data["tier_#{tier}_#{generic_item}"] = @character.details["tier_#{tier}_#{generic_item}"] ? 'yes' : 'no'
              end
            end

            @character.data[item + '_id'] = equipped_item[:item][:id]
            @character.data[item + '_ilvl'] = item_level(equipped_item)
            @character.data[item + '_name'] = equipped_item[:name]
            @character.data[item + '_quality'] = QUALITIES[equipped_item[:quality][:type].to_sym]
          rescue => err
            @character.data[item + '_ilvl'] = ''
            @character.data[item + '_id'] = ''
            @character.data[item + '_name'] = ''
            @character.data[item + '_quality'] = ''
          end
        end

        # For 2H weapons the item level is counted twice to normalise between weapon types
        if @data[:equipment][:equipped_items] && !@data[:equipment][:equipped_items].any?{ |eq_item| eq_item[:slot][:type] == "OFF_HAND" }
          items_equipped += 1
          main_hand_ilvl = item_level(@data[:equipment][:equipped_items].select{ |eq_item| eq_item[:slot][:type] == "MAIN_HAND" }.first) rescue 0
          @character.ilvl += main_hand_ilvl
        end

        CLASSIC_ERA_LEGENDARIES.values.uniq.each do |legendary|
          meant_for_character = CLASSIC_CLASSES_FOR_LEGENDARY[legendary].include?(@temp_character.class_id || @data.dig(:character_class, :id))
          @character.data["legendary_#{legendary}"] = @character.details["legendary_#{legendary}"] ? 'yes' : meant_for_character ? 'no' : 'n/a'
        end

        tier_statuses.each do |tier, amount|
          @character.data["tier_#{tier}_status"] = amount
        end

        @character.data['ilvl'] = (@character.ilvl / ([items_equipped, 1].max)).round(2) rescue 0

        @character.details['max_ilvl'] = [@character.data['ilvl'], @character.details['max_ilvl'].to_f].max
        @character.data['highest_ilvl_ever_equipped'] = @character.details['max_ilvl']
      end

      def item_level(equipped_item)
        ItemLevels.lookup(@realm.game_version, equipped_item[:item][:id]) || 0
      end

      def bonus_ids(equipped_item)
        equipped_item[:bonus_list] || []
      end

      def enchant_slots
        CLASSIC_ERA_ENCHANT_SLOTS
      end

      def tier_items_by_slot
        CLASSIC_ERA_TIER_ITEMS_BY_SLOT
      end

      def check_enchant(item, equipped_item)
        if enchant_slots.include? item
          begin
            # Only Hunters need ranged enchants
            return if item == 'ranged' && @character.character.class_id != 3

            # Off-hand items that are not weapons or shields can't be enchanted
            return if !equipped_item&.dig(:weapon) && !equipped_item&.dig(:shield_block) && item == "off_hand"

            match = equipped_item[:enchantments].reject { |e| e.dig(:enchantment_slot, :type) == 'TEMPORARY' }.first

            name = (match.dig(:display_string) || "").split('Enchanted: ').reject(&:empty?).first.split(' |').first
            source = match.dig(:source_item, :name)&.gsub("QA", "")

            display_name = if !source || name.split(" ").all? { |word| source.include? word }
              name.start_with?("+") ? " #{name}" : name
            else
              "#{source} (#{name})"
            end

            @character.data["#{item}_enchant_name"] = display_name
            @character.data["#{item}_enchant_quality"] = 3 # TODO: How to identify what is BIS?
          rescue
            @character.data["#{item}_enchant_quality"] = 0
            @character.data["#{item}_enchant_name"] = ''
          end

          permanent = equipped_item[:enchantments]&.reject { |e| e.dig(:enchantment_slot, :type) == 'TEMPORARY' }&.first
          { name: @character.data["#{item}_enchant_name"], quality: 4, id: permanent&.dig(:enchantment_id), missing: @character.data["#{item}_enchant_name"] == '' }
        end
      end
    end
  end
end
