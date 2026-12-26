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

  before_save :embed_images, if: :body_changed?
  after_commit :enqueue_delivery, on: %i[create update]

  # Files the agent attached, without images placed inside the text.
  def attached_files
    attachments.reject(&:inline?)
  end

  # Replaces the attached files with those uploaded in the editor. filenames is
  # what the agent sees there: the cache may still hold files of an earlier
  # reply, and a visible file missing from it must not get lost silently.
  def attach_uploads!(form_id, filenames)
    cached  = UploadCache.new(form_id).attachments.reject(&:inline?).group_by(&:filename)
    uploads = filenames.tally.flat_map do |filename, count|
      found = cached.fetch(filename, []).last(count)
      if found.size < count
        raise Exceptions::UnprocessableContent, __('An attachment is missing on the server, so nothing was saved. Please add it again.')
      end

      found
    end

    previous = attached_files
    uploads.each { |upload| copy_file(upload, self.class.name, id) }
    previous.each { |file| Store.remove_item(file.id) }
  end

  # Puts copies of the attached files into the editor's upload cache. Whatever
  # was in there belonged to the text the scheduled reply replaces.
  def copy_files_to_uploads(form_id)
    UploadCache.new(form_id).destroy
    attached_files.map { |file| copy_file(file, 'UploadCache', form_id) }
  end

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

    article_body, files = body_and_files_for_article

    created = Ticket::Article.create!(
      ticket_id:    ticket_id,
      type_id:      type_id,
      sender_id:    sender_id,
      subject:      subject,
      body:         article_body,
      content_type: content_type,
      to:           to,
      cc:           cc,
      internal:     false,
      attachments:  files,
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

  # An image pasted into the text points at the editor's upload cache, which is
  # gone by the time the reply is sent. So the text carries the image itself.
  def embed_images
    return if body.blank? || content_type.exclude?('text/html')

    html, images = HtmlSanitizer.replace_inline_images(body, ticket_id)
    return if images.blank?

    images.each do |image|
      type = image[:preferences]['Mime-Type'].presence || image[:preferences]['Content-Type'].to_s.split(';').first
      cid  = image[:preferences]['Content-ID'].delete('<>')
      html = html.gsub("cid:#{cid}") { "data:#{type};base64,#{Base64.strict_encode64(image[:data])}" }
    end
    self.body = html
  end

  def copy_file(file, object, o_id)
    Store.create!(
      object:      object,
      o_id:        o_id,
      data:        file.content,
      filename:    file.filename,
      preferences: file.preferences,
    )
  end

  # Images inside the text become inline attachments, exactly as Zammad does
  # when a reply is sent right away.
  def body_and_files_for_article
    return [body, attached_files] if body.blank? || content_type.exclude?('text/html')

    article_body, inline_images = HtmlSanitizer.replace_inline_images(body, ticket_id)
    [article_body, attached_files + inline_images.map { |image| image.slice(:data, :filename, :preferences) }]
  end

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
