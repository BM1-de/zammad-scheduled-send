# Zammad asks the policy of the owning object before it hands out an attachment.
class ScheduledArticlePolicy < ApplicationPolicy
  def show?
    ticket_policy.agent_read_access?
  end

  def update?
    ticket_policy.agent_update_access?
  end

  def destroy?
    update?
  end

  private

  def ticket_policy
    TicketPolicy.new(user, record.ticket)
  end
end
