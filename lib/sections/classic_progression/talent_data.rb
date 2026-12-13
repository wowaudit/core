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
        groups = @data.dig(:specializations, :specialization_groups)
        group = Array(groups).find { |entry| entry[:is_active] } || Array(groups).first
        trees = group ? group[:specializations] : @data.dig(:specializations, :specializations)
        entries = Array(trees).flat_map { |tree| tree.is_a?(Hash) ? (tree[:talents] || [tree]) : [] }
        entries = Array(@data.dig(:specializations, :talents)) if entries.empty?
        entries.filter_map { |talent| talent_row(talent) if talent.is_a?(Hash) }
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
        glyphs = @data.dig(:specializations, :glyphs) || {}
        {
          'major' => ids(glyphs[:major_glyphs] || glyphs[:major]),
          'minor' => ids(glyphs[:minor_glyphs] || glyphs[:minor]),
        }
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
