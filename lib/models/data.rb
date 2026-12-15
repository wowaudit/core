module Audit
  class Data
    SKIPPABLE = true

    class << self
      def process(character, data, skipped, realm, temp_character)
        {
          live: [
            Audit::Live::BasicData, Audit::Live::CollectionData, Audit::Live::GearData,
            Audit::Live::InstanceData, Audit::Live::ProfessionData, Audit::Live::PvPData,
            Audit::Live::QuestData, Audit::Live::ReputationData, Audit::Live::DelveData,
            Audit::Live::TimelineData, Audit::Live::HistoricalData, Audit::Live::ExternalData
          ],
          classic_era: [
            Audit::ClassicEra::BasicData,
            Audit::ClassicEra::GearData,
            Audit::ClassicEra::TalentData,
            Audit::ClassicEra::PvPData,
            Audit::ClassicEra::ExternalData,
          ],
          classic_progression: [
            Audit::ClassicProgression::BasicData,
            Audit::ClassicProgression::CollectionData,
            Audit::ClassicProgression::GearData,
            Audit::ClassicProgression::InstanceData,
            Audit::ClassicProgression::ProfessionData,
            Audit::ClassicProgression::TalentData,
            Audit::ClassicProgression::PvPData,
            Audit::ClassicProgression::ExternalData,
          ],
          classic_anniversary: [
            Audit::ClassicAnniversary::BasicData,
            Audit::ClassicAnniversary::GearData,
            Audit::ClassicAnniversary::TalentData,
            Audit::ClassicAnniversary::PvPData,
            Audit::ClassicAnniversary::ExternalData,
          ],
          classic_forever: [
            Audit::ClassicEra::BasicData,
            Audit::ClassicForever::GearData,
            Audit::ClassicForever::ProfessionData,
            Audit::ClassicForever::QuestData,
            Audit::ClassicForever::InstanceData,
            Audit::ClassicForever::TalentData,
            Audit::ClassicForever::ExternalData,
            Audit::ClassicEra::PvPData,
          ],
        }[realm.game_version.to_sym].each do |type|
          next if skipped && type::SKIPPABLE

          type.new(character, data, skipped, realm, temp_character).add
        end
      end
    end

    def initialize(character, data, skipped, realm, temp_character)
      @character = character
      @temp_character = temp_character
      @data = data
      @skipped = skipped
      @realm = realm

      if !@skipped && !GAME_VERSIONS_WITHOUT_ACHIEVEMENTS.include?(@realm.game_version.to_s)
        @achievements = @data[:achievements]
                          .group_by{ |ach| ach[:id] }
                          .transform_values(&:first)
      end
    end
  end
end
