class Command
  include Mongoid::Document
  include Mongoid::Timestamps
  include Wheaties::ReadOnly::Guard

  # Attributes
  attr_accessor :commit_message, :find_by_regex_match_data

  # Fields
  field :body, type: String, default: ''
  field :created_by, type: String
  field :desc, type: String
  field :events, type: Array, default: []
  field :help, type: Array
  field :name, type: String
  field :regex, type: Boolean, default: false
  field :updated_by, type: String
  field :url_title, type: String
  field :usage, type: String
  field :used_at, type: Time
  field :used_by, type: String
  field :uses, type: Integer, default: 0

  # Callbacks
  before_create :generate_description
  before_create :generate_url_title
  after_save :create_new_version

  # Associations
  embeds_many :versions

  def self.find_by_name(name)
    command_cache.get(name) || not_found!(name)
  rescue Mongoid::Errors::DocumentNotFound
    not_found!(name)
  end

  def self.find_by_regex(input)
    return unless find_by_regex_enabled?

    # Find the first regex-enabled command that matches the input
    command = where(regex: true).find { |command| input.match?(command.name) }
    return unless command

    # Add regex match data to the command instance before returning it
    command.find_by_regex_match_data = input.match(command.name)

    command
  end

  def self.find_by_regex_enabled?
    ENV.fetch('FIND_COMMANDS_BY_REGEX', 'true') == 'true'
  end

  def assign_value(value, message)
    raise("#assign_value is not implemented by #{self.class.name}")
  end

  def built_in?
    false
  end

  def invoke(environment)
    Wheaties::NullInvocationResult.new
  end

  def update_usage_stats(used_by:)
    timeless.update_attributes(used_at: Time.current, used_by: used_by, uses: uses + 1)
  end

  def url
    "#{ENV['WHEATIES_BASE_URL']}/c/#{url_title}"
  end

  private

  def self.command_cache
    Thread.current[:wheaties_command_cache] ||= Wheaties::CommandCache.new
  end
  private_class_method :command_cache

  def self.not_found!(name)
    raise(Wheaties::CommandNotFoundError.new(command_name: name))
  end
  private_class_method :not_found!

  def create_new_version
    # Don't create a new version unless the command body changed
    return unless previous_changes.key?('body')

    version_attributes = attributes.with_indifferent_access.
      slice(:body, :events, :name, :regex).
      merge({ commit_message: commit_message, created_by: updated_by })

    versions.create!(version_attributes)
  end

  def generate_description
    self.desc = body.lines.first.strip
  end

  def generate_url_title
    digest = Digest::SHA256.hexdigest(name).first(5)
    self.url_title = "#{digest}-#{name.parameterize}"
  end
end
