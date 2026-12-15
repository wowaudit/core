module Wowaudit
  module Retrievers
    class Blizzard
      def self.retrieve(all_characters, output = {}, commit_changes = true, failed = [])
        api_limited = []

        all_characters.group_by { |ch| ch.realm.namespace }.each do |namespace, characters|
          region = characters.first.realm.region
          Audit.timestamp = region
          RBattlenet.set_options(namespace: namespace, region: region, locale: (region == "US" ? "en_US" : "en_GB"), response_type: :hash, concurrency: 25, timeout: 60, retries: 5, eager_children: true)

          media_field = self.media_field_for(characters)

          RBattlenet::Wow::Character.find(
            characters.map do |ch|
              Audit.verify_details(ch, ch.details, ch.realm)

              self.subject_for(ch).merge(
                season: Audit::Season.current.id,
                source: ch,
                timestamp: self.last_modified_for_character(ch),
              )
            end,
            fields: FIELDS[characters.first.realm.game_version.to_sym] + Wowaudit.extra_fields + media_field,
          ) do |character, response|
            begin
              output[character[:source]] = Wowaudit::Results::Blizzard.new(character[:source], response, commit_changes, character[:skipped])
            rescue Wowaudit::Exception::ApiLimitReached
              api_limited << character[:source]
            rescue Wowaudit::Exception::CharacterUnavailable => error
              raise error unless Wowaudit.ignore_unavailable
              failed << character[:source]
            end
          end
        end

        if api_limited.any?
          raise Wowaudit::Exception::ApiLimitReached unless Wowaudit.retry_on_api_limit
          self.retrieve(api_limited, output, commit_changes, failed)
        else
          output
        end
      end

      def self.retrieve_group(team_id)
        team = Audit::Team.where(id: team_id).first
        return if team && GAME_VERSIONS_WITHOUT_API.include?(team.guild.game_version.to_s)

        if team && team.characters.any?
          failed = []
          output = retrieve(team.characters.first(100), {}, false, failed)
          Audit::Logger.t(INFO_TEAM_REFRESHED + "#{output.length} characters.", team.id)

          section = {
            live: Audit::Live,
            classic_progression: Audit::ClassicProgression,
            classic_era: Audit::ClassicEra,
            classic_anniversary: Audit::ClassicAnniversary,
            tournament: Audit::ClassicEra,
          }[team.guild.realm.game_version.to_sym]

          spreadsheet_results = output.values.select { |result| team.spreadsheet_visible?(result.character) }
          if spreadsheet_results.any? && STORAGE.key?(team.guild.realm.game_version.to_sym)
            Audit::Writer.write(team, spreadsheet_results.sort_by { |result| result.character.name }, section::HeaderData.altered_header(team))
          end

          Audit::Writer.update_db(output.values, failed)
          Wowaudit::Metadata.store_all(output.values) if output.values.any?
        else
          Audit::Logger.t(INFO_TEAM_EMPTY, team_id)
        end
      end

      # Ruleset renders now live under character/<prefix>/<zone>. A stored zone
      # alone still needs one media fetch so the prefix can be recorded.
      def self.media_field_for(characters)
        characters.any? { |character| needs_media?(character) } ? [:media] : []
      end

      def self.needs_media?(character)
        return true if character.media_zone.nil?

        GAME_VERSIONS_WITH_RULESETS.include?(character.realm.game_version.to_s) && character.media_prefix.nil?
      end

      def self.subject_for(character)
        if GAME_VERSIONS_WITH_RULESETS.include?(character.realm.game_version.to_s)
          { name: "#{character.name}-#{character.surname}".downcase }
        else
          { name: character.name.downcase, realm: character.realm.slug }
        end
      end

      def self.last_modified_for_character(character)
        # Don't skip a character if the last refresh was made with an older version,
        # when the new week has started, or when the character's last refresh failed
        return 0 if character.details['current_version'] < CURRENT_VERSION[character.realm.game_version.to_sym]
        return 0 if character.details['current_period'] < Audit.period
        return 0 if character.status != "tracking"
        return 0 unless defined?(REGISTER) && REGISTER # Don't skip in development
        return 0 if PREVENT_SKIP_TIMESTAMP.to_i > character.refreshed_at.to_i

        character.details.dig('last_refresh', 'blizzard_last_modified')
      end
    end
  end
end
