# A reply an agent has written but that should reach the customer later.
#
# It is deliberately *not* a Ticket::Article yet: an article created upfront
# would already show up in the ticket, count towards SLA and fire triggers long
# before the customer sees anything.
class ScheduledArticle < ApplicationModel
  include ChecksHtmlSanitized

  # The pending reply is shown in the ticket as HTML, so it is filtered like any
  # other article, not only once it is sent.
  sanitized_html :body

  STATES = %w[pending sent canceled failed].freeze

  belongs_to :ticket
  belongs_to :article, class_name: 'Ticket::Article', optional: true

  validates :state,   inclusion: { in: STATES }
  validates :send_at, presence: true
  validate  :recipient_present_for_email
  # Only on create: an entry whose time passed while Zammad was down should
  # still go out afterwards rather than expire.
  validate  :send_at_in_future, on: :create

  def email?
    type_id == Ticket::Article::Type.lookup(name: 'email')&.id
  end

  after_commit :enqueue_delivery, on: %i[create update]

  def pending?
    state == 'pending'
  end

  def cancel!
    return false if !pending?

    update!(state: 'canceled')
    true
  end

  # Materialises the real article. Zammad's own
  # Ticket::Article::EnqueueCommunicateEmailJob then takes over and delivers it.
  def deliver!
    return false if !pending?

    created = Ticket::Article.create!(
      ticket_id:    ticket_id,
      type_id:      type_id,
      sender_id:    sender_id,
      subject:      subject,
      body:         body,
      content_type: content_type,
      to:           to,
      cc:           cc,
      internal:     false,
      # keep the authoring agent as the article's author, not the job runner
      created_by_id: created_by_id,
      updated_by_id: created_by_id,
    )

    update!(state: 'sent', article_id: created.id)
    true
  rescue => e
    update!(state: 'failed', error_message: e.message.truncate(3000))
    raise
  end

  private

  # Switching the article type to email does not fill Zammad's To field — only
  # the reply action does. Without this the job would happily create an article
  # with no recipient, mark itself sent and never deliver anything.
  def recipient_present_for_email
    return if !email?
    return if to.present?

    errors.add(:to, 'is required when scheduling an email')
  end

  def send_at_in_future
    return if send_at.blank?
    return if send_at > Time.current

    errors.add(:send_at, 'must be in the future')
  end

  def enqueue_delivery
    return if !pending?
    return if !saved_change_to_attribute?(:send_at) && !previously_new_record?

    # The job re-checks the state on execution, so a stale enqueue is harmless.
    ScheduledArticleSendJob.set(wait_until: send_at).perform_later(id)
  end
end
