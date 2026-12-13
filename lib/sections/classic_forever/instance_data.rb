module Audit
  module ClassicForever
    class InstanceData < Data
      def add
        achievements = @data[:achievements]
        return unless achievements.is_a?(Array)

        completed_achievement_ids = achievements.each_with_object({}) do |achievement, ids|
          ids[achievement[:id]] = true if achievement[:completed_timestamp]
        end
        completed_criteria = completed_criteria_ids(achievements)

        kills = VALID_RAIDS[:classic_forever].flat_map do |raid|
          raid['encounters'].map do |encounter|
            ids = Array(encounter.dig('raid_ids', 'normal'))
            killed = ids.any? { |id| completed_criteria[id] || completed_achievement_ids[id] }
            killed ? 1 : 0
          end
        end

        @character.data['raids_normal'] = kills.join('|')
        @character.data['achievements_completed'] = completed_achievement_ids.size
        # Exploration achievements are the only ones that award no legacy point, and they are
        # named "Explore ...". "Explorer" itself does award a point.
        @character.data['legacy_points'] = achievements.count do |achievement|
          achievement[:completed_timestamp] && !achievement.dig(:achievement, :name).to_s.start_with?('Explore ')
        end
      end

      private

      def completed_criteria_ids(achievements)
        achievements.each_with_object({}) do |achievement, ids|
          collect_criteria(achievement[:criteria], ids)
        end
      end

      def collect_criteria(criteria, ids)
        return unless criteria.is_a?(Hash)

        ids[criteria[:id]] = true if criteria[:is_completed] && criteria[:id]
        Array(criteria[:child_criteria]).each { |child| collect_criteria(child, ids) }
      end
    end
  end
end
