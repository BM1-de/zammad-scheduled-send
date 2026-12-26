class ScheduledArticlesController < ApplicationController
  prepend_before_action :authentication_check

  # GET /api/v1/scheduled_articles?ticket_id=42
  def index
    ticket = Ticket.find(params[:ticket_id])
    # An empty list rather than an error: the classic view asks on every ticket,
    # also when a customer has it open.
    return render json: [] if !authorized?(ticket, :agent_read_access?)

    render json: ScheduledArticle.where(ticket_id: ticket.id).reorder(send_at: :asc)
  end

  # POST /api/v1/scheduled_articles
  def create
    record = ScheduledArticle.new(scheduled_article_params.merge(type_and_sender_by_name))
    authorize_ticket_access!(record.ticket_id)
    record.save!
    discard_shared_draft(record.ticket, params[:shared_draft_id])

    render json: record, status: :created
  end

  # PUT /api/v1/scheduled_articles/:id
  def update
    record = editable_record
    record.update!(scheduled_article_params.slice(:send_at, :body, :subject, :to, :cc))

    render json: record
  end

  # DELETE /api/v1/scheduled_articles/:id
  def destroy
    record = editable_record
    record.cancel!

    render json: record
  end

  private

  # Agents only. Customers may read and update their own tickets, but a reply
  # that has not been sent yet is none of their business.
  def editable_record
    ScheduledArticle.find(params[:id]).tap { |record| authorize_ticket_access!(record.ticket_id) }
  end

  def authorize_ticket_access!(ticket_id)
    authorize!(Ticket.find(ticket_id), :agent_update_access?)
  end

  # Sending a reply consumes the shared draft it was written in — Zammad does
  # that in TicketsController#handle_shared_draft. Scheduling has to do the
  # same, otherwise the draft stays behind and the reply exists twice.
  def discard_shared_draft(ticket, shared_draft_id)
    return if shared_draft_id.blank?

    draft = Ticket::SharedDraftZoom.find_by(id: shared_draft_id)
    return if draft.nil?

    if draft.ticket != ticket
      raise Exceptions::UnprocessableContent, __('Shared draft cannot be selected for this ticket.')
    end

    draft.destroy
  end

  # The desktop view knows article types and senders by name, not by id.
  def type_and_sender_by_name
    resolved = {}
    resolved[:type_id]   = Ticket::Article::Type.lookup(name: params[:type])&.id     if params[:type_id].blank? && params[:type].present?
    resolved[:sender_id] = Ticket::Article::Sender.lookup(name: params[:sender])&.id if params[:sender_id].blank? && params[:sender].present?
    resolved
  end

  def scheduled_article_params
    params.permit(:ticket_id, :type_id, :sender_id, :subject, :body, :content_type,
                  :to, :cc, :send_at, :cancel_on_customer_reply)
  end
end
