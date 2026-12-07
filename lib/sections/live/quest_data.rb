module Audit
  module Live
    class QuestData < Data
      def add
        if @achievements
          @character.data['quests_done_total'] = @achievements[508][:criteria][:child_criteria].first[:amount] rescue 0
          @character.data['wqs_done_total'] = @achievements[11132][:criteria][:child_criteria].first[:amount] rescue 0
          @character.data['dailies_done_total'] = @achievements[977][:criteria][:child_criteria].first[:amount] rescue 0

          completed = (@achievements[Season.current.data[:catalyst_charge_achievement_id]][:criteria][:is_completed] ? 'yes' : 'no') rescue 'no'
          @character.details['catalyst_charges'][Season.current.id.to_s] = completed
          @character.data['catalyst_charge_completed'] = completed
        end

        @character.data['unity_against_the_void_weekly'] = 'no'
        @character.data['legends_of_the_haranir_weekly'] = 'no'
        @character.data['weekly_abundance'] = 'no'
        @character.data['saltherils_soiree'] = 'no'
        @character.data['stormarion_assault'] = 'no'
        @character.data['voidforge_quest'] = 'no'

        folio_quests = 0
        @data.dig(:completed_quests, :quests)&.lazy&.each do |quest|
          @character.data['unity_against_the_void_weekly'] = 'yes' if UNITY_WEEKLY_QUESTS.include? quest[:id]
          @character.data['legends_of_the_haranir_weekly'] = 'yes' if HARANIR_WEEKLY_QUESTS.include? quest[:id]
          @character.data['weekly_abundance'] = 'yes' if ABUNDANCE_WEEKLY_QUESTS.include? quest[:id]
          @character.data['stormarion_assault'] = 'yes' if STORMARION_WEEKLY_QUESTS.include? quest[:id]
          @character.data['saltherils_soiree'] = 'yes' if SALTHERIL_WEEKLY_QUESTS.include? quest[:id]
          @character.data['voidforge_quest'] = 'yes' if quest[:id] == 94625
          if (achievement_id = OMNIUM_FOLIO_POINT_QUESTS[quest[:id]])
            folio_quests += 1 unless @achievements&.dig(achievement_id, :criteria, :is_completed)
          end

          if (prey_difficulty = PREY_QUEST_DIFFICULTY_BY_ID[quest[:id]])
            @character.prey_info[prey_difficulty] += 1
          end
        end

        @character.data['normal_preys_weekly'] = @character.prey_info[:normal]
        @character.data['hard_preys_weekly'] = @character.prey_info[:hard]
        @character.data['nightmare_preys_weekly'] = @character.prey_info[:nightmare]

        if (current = @character.data['folio_amount'])
          @character.data['folio_amount'] = "#{current.to_i + folio_quests} / 7"
        end

        unless !@data[:completed_quests]
          @character.data['weekly_event_completed'] = @data.dig(:completed_quests, :quests)&.lazy&.any? { |quest| WEEKLY_EVENT_QUESTS.include? quest[:id] } ? 'yes' : 'no'
        end
      end
    end
  end
end
