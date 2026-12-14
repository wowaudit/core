module Audit
  module ClassicEra
    # Three talent trees, the same shape Forever stores. Trees are matched by name, because the era and anniversary
    # specialization ids are not the Forever ones. The spec is the tree with the most points. Bear is not split out.
    class TalentData < Data
      TREE_NAMES = {
        1 => [%w[Arms], %w[Fury], %w[Protection]],
        2 => [%w[Holy], %w[Protection], %w[Retribution]],
        3 => [['Beast Mastery'], ['Marksmanship'], ['Survival']],
        4 => [%w[Assassination], %w[Combat], %w[Subtlety]],
        5 => [%w[Discipline], %w[Holy], %w[Shadow]],
        7 => [%w[Elemental], %w[Enhancement], %w[Restoration]],
        8 => [%w[Arcane], %w[Fire], %w[Frost]],
        9 => [%w[Affliction], %w[Demonology], %w[Destruction]],
        11 => [['Balance'], ['Feral Combat', 'Feral'], ['Restoration']],
      }.freeze

      def add
        specs = @data[:specializations] if @data.is_a?(Hash)
        return unless specs.is_a?(Hash)

        group = Array(specs[:specialization_groups]).find { |spec_group| spec_group.is_a?(Hash) && spec_group[:is_active] }
        return unless group

        class_id = @data.dig(:character_class, :id) || @temp_character.class_id
        return unless FOREVER_SPEC_IDS[class_id]

        talents = (group[:specializations] || []).flat_map do |tree|
          index = tree_index(class_id, tree)
          next [] unless index

          (tree[:talents] || []).map do |talent|
            {
              'tree' => index + 1,
              'id' => talent.dig(:talent, :id),
              'spell_id' => talent.dig(:spell_tooltip, :spell, :id),
              'name' => talent.dig(:talent, :name) || talent.dig(:spell_tooltip, :spell, :name),
              'rank' => talent[:talent_rank].to_i,
            }
          end
        end

        @character.details['talents'] = talents
        @character.derived_spec_id = spec_id_for(class_id, talents)
      end

      private

      def tree_index(class_id, tree)
        # Forever nests the name under specialization. Era and anniversary put it on the tree as specialization_name.
        name = tree.dig(:specialization, :name).presence || tree[:specialization_name].to_s
        index = (TREE_NAMES[class_id] || []).index { |names| names.any? { |candidate| name.casecmp?(candidate) } }
        return index if index

        FOREVER_TALENT_TREES[class_id]&.index(tree.dig(:specialization, :id))
      end

      def spec_id_for(class_id, talents)
        points = (1..3).map { |tree| talents.select { |talent| talent['tree'] == tree }.sum { |talent| talent['rank'] } }
        return if points.max.zero?

        FOREVER_SPEC_IDS[class_id][points.index(points.max)]
      end
    end
  end
end
