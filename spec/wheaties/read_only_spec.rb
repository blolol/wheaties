require 'spec_helper'

describe Wheaties::ReadOnly do
  before { ENV['WHEATIES_READ_ONLY'] = 'true' }
  after { ENV.delete('WHEATIES_READ_ONLY') }

  # A command as Mongo would load it, without a database. Like many stored commands, it has no
  # `events` or `regex`, so Mongoid fills in their defaults and counts them as changes.
  let(:command) do
    PlainTextCommand.instantiate('_id' => BSON::ObjectId.new, '_type' => 'PlainTextCommand',
      'name' => 'hello', 'body' => 'Hello!', 'uses' => 1)
  end

  def run_save_callbacks(document)
    document.send(:refuse_changes_when_read_only)
  end

  it 'reads WHEATIES_READ_ONLY' do
    expect(described_class).to be_enabled
    ENV['WHEATIES_READ_ONLY'] = ''
    expect(described_class).not_to be_enabled
  end

  it 'points to the v3 editor, which can be somewhere else' do
    expect(described_class.message).to end_with('Edit them at https://blolol.com/commands')
    ENV['WHEATIES_V3_EDITOR_URL'] = 'https://blolol.dev/commands'
    expect(described_class.message).to end_with('https://blolol.dev/commands')
  ensure
    ENV.delete('WHEATIES_V3_EDITOR_URL')
  end

  describe 'Guard' do
    it 'refuses changes to a command' do
      command.body = 'Goodbye!'
      expect { run_save_callbacks(command) }.to raise_error(described_class::Error, /moved to Wheaties v3/)
    end

    it 'refuses new commands' do
      expect { run_save_callbacks(PlainTextCommand.new(name: 'new', body: 'New')) }
        .to raise_error(described_class::Error)
    end

    it 'refuses to delete a command' do
      expect { command.send(:refuse_destroy_when_read_only) }.to raise_error(described_class::Error)
    end

    it 'still saves usage stats' do
      command.assign_attributes(used_at: Time.now, used_by: 'ross', uses: 2)
      expect { run_save_callbacks(command) }.not_to raise_error
    end

    it 'still refuses a change to a field that was missing' do
      command.events = %w(on_join)
      expect { run_save_callbacks(command) }.to raise_error(described_class::Error)
    end

    it 'allows everything when read-only mode is off' do
      ENV.delete('WHEATIES_READ_ONLY')
      command.body = 'Goodbye!'
      expect { run_save_callbacks(command) }.not_to raise_error
    end

    it 'runs before every save' do
      expect(Command._save_callbacks.map(&:filter)).to include(:refuse_changes_when_read_only)
      expect(Command._destroy_callbacks.map(&:filter)).to include(:refuse_destroy_when_read_only)
    end
  end
end

describe Wheaties::AssignmentEvent do
  let(:bot) { double('bot', nick: 'Wheaties') }
  let(:message) { double('message', bot: bot, message: 'Wheaties: hello is world') }

  before { ENV['WHEATIES_READ_ONLY'] = '1' }
  after { ENV.delete('WHEATIES_READ_ONLY') }

  it 'points to the v3 editor instead of assigning, in read-only mode' do
    expect(Command).not_to receive(:where)
    expect(message).to receive(:reply).with(
      "Sorry! Wheaties' commands are being migrated to the new blolol.com. For now, edit them at " \
        'https://blolol.com/commands. Creating and adding to commands in the chat will be restored ' \
        'shortly.', true)
    described_class.new(message).run
  end
end
