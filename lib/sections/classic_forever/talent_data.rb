module Audit
  module ClassicForever
    class TalentData < Data
      def add
        group = (@data.dig(:specializations, :specialization_groups) || []).find { |spec_group| spec_group[:is_active] }
        return unless group

        class_id = @data.dig(:character_class, :id) || @temp_character.class_id
        tree_ids = FOREVER_TALENT_TREES[class_id]
        return unless tree_ids

        talents = (group[:specializations] || []).flat_map do |tree|
          index = tree_ids.index(tree.dig(:specialization, :id))
          next [] unless index

          (tree[:talents] || []).map do |talent|
            {
              'tree' => index + 1,
              'id' => talent.dig(:talent, :id),
              'spell_id' => talent.dig(:spell_tooltip, :spell, :id),
              'name' => talent.dig(:talent, :name),
              'rank' => talent[:talent_rank].to_i,
            }
          end
        end

        @character.details['talents'] = talents
        @character.derived_spec_id = spec_id_for(class_id, talents)
      end

      private

      # The first tree with the most points decides the spec, like the WoWSims exporter addon does
      def spec_id_for(class_id, talents)
        points = (1..3).map { |tree| talents.select { |talent| talent['tree'] == tree }.sum { |talent| talent['rank'] } }
        return if points.max.zero?

        tree_index = points.index(points.max)
        return FOREVER_FERAL_BEAR_SPEC_ID if class_id == 11 && tree_index == 1 && feral_bear?(talents)

        FOREVER_SPEC_IDS[class_id][tree_index]
      end

      def feral_bear?(talents)
        ranks = talents.to_h { |talent| [talent['id'], talent['rank']] }
        ranks[FOREVER_THICK_HIDE].to_i > 0 && ranks[FOREVER_SHREDDING_ATTACKS].to_i.zero?
      end
    end
  end
end
