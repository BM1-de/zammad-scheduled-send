class ScheduledArticleSendJob < ApplicationJob
  retry_on StandardError, wait: 5.minutes, attempts: 3

  def perform(scheduled_article_id)
    record = ScheduledArticle.find_by(id: scheduled_article_id)
    return if record.nil?

    # The database decides, not the queue: cancelled or rescheduled entries are
    # simply skipped, so we never have to delete an enqueued job.
    return if !record.pending?

    # Ticket may have been merged or deleted in the meantime.
    if record.ticket.nil?
      record.update!(state: 'canceled', error_message: 'ticket no longer available')
      return
    end

    if record.cancel_on_customer_reply && customer_replied_since_scheduling?(record)
      record.update!(state: 'canceled', error_message: 'customer replied before send time')
      return
    end

    # Without Transaction.execute the trigger and notification events stay in
    # this worker thread's buffer until some later job commits a transaction.
    # Running as the author records the ticket changes as theirs, not the system's.
    UserInfo.with_user_id(record.created_by_id) do
      Transaction.execute { record.deliver! }
    end
  end

  private

  def customer_replied_since_scheduling?(record)
    customer_sender_id = Ticket::Article::Sender.find_by(name: 'Customer')&.id
    return false if customer_sender_id.nil?

    record.ticket.articles
          .where(sender_id: customer_sender_id)
          .where(created_at: record.created_at..)
          .exists?
  end
end
