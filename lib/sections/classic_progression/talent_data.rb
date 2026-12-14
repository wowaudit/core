module Audit
  module ClassicProgression
    # MoP talents are one pick per tier, not three trees. The string is one digit per tier, the column plus one, which
    # is what the MoP sim reads. Glyphs are the spell or item ids of the major and minor glyphs.
    class TalentData < Data
      def add
        talents = selected_talents
        glyphs = glyph_ids
        return if talents.empty? && glyphs['major'].empty? && glyphs['minor'].empty?

        @character.details['talents'] = talents if talents.any?
        if (string = talent_string(talents))
          @character.details['talent_string'] = string
        end
        @character.details['glyphs'] = glyphs if glyphs['major'].any? || glyphs['minor'].any?
      end

      private

      def selected_talents
        talent_entries.filter_map { |talent| talent_row(talent) if talent.is_a?(Hash) }
      end

      # Some characters return a hash of specialization groups. Others return the specs themselves as an array, and
      # digging a symbol out of that array raises.
      def talent_entries
        field = @data[:specializations] if @data.is_a?(Hash)
        case field
        when Array
          active = field.find { |entry| entry.is_a?(Hash) && entry[:is_active] } || field.first
          active.is_a?(Hash) ? Array(active[:talents]) : []
        when Hash
          groups = field[:specialization_groups]
          if groups.is_a?(Array)
            group = groups.find { |entry| entry.is_a?(Hash) && entry[:is_active] } || groups.first
            if group.is_a?(Hash)
              from_trees = Array(group[:specializations]).flat_map { |tree| tree.is_a?(Hash) ? Array(tree[:talents]) : [] }
              return from_trees if from_trees.any?
            end
          end
          Array(field[:talents])
        else
          []
        end
      end

      def talent_row(talent)
        tier = talent[:tier_index] || talent[:tier] || talent[:row]
        column = talent[:column_index] || talent[:column]
        return if tier.nil? || column.nil?

        {
          'tier' => tier.to_i,
          'column' => column.to_i,
          'spell_id' => talent.dig(:spell_tooltip, :spell, :id) || talent.dig(:spell, :id),
          'name' => talent.dig(:talent, :name) || talent.dig(:spell_tooltip, :spell, :name) || talent[:name],
        }
      end

      # "213132" when every tier from 0 through 5 has a column. A gap leaves the string unset.
      def talent_string(talents)
        by_tier = talents.to_h { |talent| [talent['tier'], talent['column']] }
        return unless (0..5).all? { |tier| by_tier[tier] }

        (0..5).map { |tier| by_tier[tier].to_i + 1 }.join
      end

      def glyph_ids
        glyphs = glyphs_payload
        {
          'major' => ids(glyphs[:major_glyphs] || glyphs[:major]),
          'minor' => ids(glyphs[:minor_glyphs] || glyphs[:minor]),
        }
      end

      def glyphs_payload
        field = @data[:specializations] if @data.is_a?(Hash)
        case field
        when Hash
          return field[:glyphs] if field[:glyphs].is_a?(Hash)

          group = Array(field[:specialization_groups]).find { |entry| entry.is_a?(Hash) && entry[:is_active] }
          group.is_a?(Hash) && group[:glyphs].is_a?(Hash) ? group[:glyphs] : {}
        when Array
          entry = field.find { |item| item.is_a?(Hash) && item[:glyphs].is_a?(Hash) }
          entry ? entry[:glyphs] : {}
        else
          {}
        end
      end

      def ids(entries)
        Array(entries).filter_map do |entry|
          next unless entry.is_a?(Hash)

          entry.dig(:spell_tooltip, :spell, :id) || entry.dig(:spell, :id) || entry.dig(:item, :id) || entry[:id]
        end
      end
    end
  end
end
