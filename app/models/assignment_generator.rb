# frozen_string_literal: true

class AssignmentGenerator
  include ActiveModel::Model
  include ActiveModel::Attributes

  attribute :roster_id, :integer
  attribute :start_date, :date
  attribute :end_date, :date
  attribute :auto_assign, :boolean

  validates :roster, presence: true
  validates :definitions, presence: true
  validates :start_date, presence: true
  validates :end_date, presence: true,
                       comparison: { greater_than_or_equal_to: :start_date,
                                     if: -> { start_date.present? && end_date.present? },
                                     message: :must_not_be_before_start }
  validate :definitions_are_valid

  def perform
    perform!
    true
  rescue ActiveModel::ValidationError, ActiveRecord::RecordInvalid
    false
  end

  def roster
    return @roster if defined?(@roster)

    @roster = Roster.find_by(id: roster_id)
  end

  def definitions
    @definitions ||= [AssignmentGeneratorDefinition.new]
  end

  def definitions_attributes=(attrs)
    collection = attrs.sort_by { |key, _| key.to_i }.map { |_, value| value }
    @definitions = collection.map { |attributes| AssignmentGeneratorDefinition.new(attributes) }
  end

  def peek_next_user
    user_iterator.peek
  end

  def reset_iterator
    @user_iterator = nil
  end

  private

  def definitions_are_valid
    definitions.each do |definition|
      errors.merge!(definition.errors) unless definition.valid?
    end
  end

  def perform!
    validate!
    create_assignments
  rescue ActiveRecord::RecordInvalid => e
    errors.merge! e.record.errors
    raise e
  end

  def create_assignments
    ActiveRecord::Base.transaction do
      assignments = definitions.map do |definition|
        build_assignments_with_group(definition)
      end.flatten
      assignments = with_users_assigned_to(assignments) if auto_assign && roster.users.present?
      assignments.each(&:save!)
    end
  end

  def selected_weekdays?(definition, date)
    definition.weekdays.include?(date.strftime('%A'))
  end

  def end_datetime_for_assignment(date, definition)
    date += 1.day if definition.overnight?
    Time.zone.local(
      date.year,
      date.month,
      date.day,
      definition.end_time.hour,
      definition.end_time.min
    )
  end

  def each_week
    week_start = start_date
    while week_start <= end_date
      week_end = [week_start.end_of_week(:monday), end_date].min
      yield week_start, week_end
      week_start = week_end + 1.day
    end
  end

  def user_iterator
    unless @user_iterator
      @user_iterator = roster.users.order(:last_name).cycle
      last_assigned = roster.assignments.order(:end_datetime).last&.user
      if last_assigned && roster.users.include?(last_assigned)
        @user_iterator.next while @user_iterator.peek != last_assigned
        @user_iterator.next
      end
    end

    @user_iterator
  end

  def with_users_assigned_to(assignments)
    assignments.each do |assignment|
      assignment.user = user_iterator.next
    end
  end

  def build_assignments_with_group(definition)
    assignments = []
    each_week do |week_start, week_end|
      assignment_group = AssignmentGroup.create!(name: definition.group) if definition.group.present?

      (week_start..week_end).select { |date| selected_weekdays?(definition, date) }.each do |date|
        assignments << roster.assignments.build(
          end_datetime: end_datetime_for_assignment(date, definition),
          assignment_group:,
          credits: definition.credits
        )
      end
    end
    assignments
  end
end
