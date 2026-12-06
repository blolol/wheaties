require 'wheaties/errors'

module Wheaties
  #
  # Read-only mode, for the cutover to Wheaties v3 (BLOL-163). With WHEATIES_READ_ONLY set, commands
  # can't be created, changed or deleted, in chat or by a Ruby command (the editor has the same
  # flag), and chat assignments point to v3's editor instead. Usage stats still save. Unsetting it
  # and restarting undoes it.
  #
  module ReadOnly
    class Error < Wheaties::Error; end

    DEFAULT_EDITOR_URL = 'https://blolol.com/commands'.freeze

    # What the bot may still change: its own bookkeeping, not a command
    USAGE_STATS = %w(used_at used_by uses).freeze

    def self.enabled?
      %w(1 true yes).include?(ENV['WHEATIES_READ_ONLY'].to_s.strip.downcase)
    end

    # Where commands are edited now
    def self.editor_url
      ENV['WHEATIES_V3_EDITOR_URL'].presence || DEFAULT_EDITOR_URL
    end

    def self.message
      "Wheaties' commands have moved to Wheaties v3, so they can't be changed here. " \
        "Edit them at #{editor_url}"
    end

    # The reply to a chat assignment
    def self.assignment_message
      "Sorry! Wheaties' commands are being migrated to the new blolol.com. For now, edit them at " \
        "#{editor_url}. Creating and adding to commands in the chat will be restored shortly."
    end

    # For Command: refuses to save or delete a command, unless only its usage stats changed
    module Guard
      extend ActiveSupport::Concern

      included do
        before_save :refuse_changes_when_read_only
        before_destroy :refuse_destroy_when_read_only
      end

      private

      def refuse_changes_when_read_only
        return unless ReadOnly.enabled?
        return if persisted? && (command_changes - USAGE_STATS).empty?

        raise ReadOnly::Error, ReadOnly.message
      end

      # The fields that changed, apart from defaults that Mongoid filled in for fields missing from
      # the stored document, which it counts as changes
      def command_changes
        changes.reject do |field, (old_value, new_value)|
          old_value.nil? && fields.key?(field) && new_value == fields[field].eval_default(self)
        end.keys
      end

      def refuse_destroy_when_read_only
        raise ReadOnly::Error, ReadOnly.message if ReadOnly.enabled?
      end
    end
  end
end
