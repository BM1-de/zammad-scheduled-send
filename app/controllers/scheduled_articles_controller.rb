class ScheduledArticlesController < ApplicationController
  prepend_before_action :authentication_check

  # GET /api/v1/scheduled_articles?ticket_id=42
  def index
    render json: accessible_scope.where(ticket_id: params[:ticket_id]).reorder(send_at: :asc)
  end

  # POST /api/v1/scheduled_articles
  def create
    record = ScheduledArticle.new(scheduled_article_params)
    authorize_ticket_access!(record.ticket_id)
    record.save!

    render json: record, status: :created
  end

  # PUT /api/v1/scheduled_articles/:id
  def update
    record = accessible_scope.find(params[:id])
    record.update!(scheduled_article_params.slice(:send_at, :body, :subject, :to, :cc))

    render json: record
  end

  # DELETE /api/v1/scheduled_articles/:id
  def destroy
    record = accessible_scope.find(params[:id])
    record.cancel!

    render json: record
  end

  private

  def accessible_scope
    ScheduledArticle.where(ticket_id: TicketPolicy::ReadScope.new(current_user).resolve.select(:id))
  end

  def authorize_ticket_access!(ticket_id)
    authorize!(Ticket.find(ticket_id), :update?)
  end

  def scheduled_article_params
    params.permit(:ticket_id, :type_id, :sender_id, :subject, :body, :content_type,
                  :to, :cc, :send_at, :cancel_on_customer_reply)
  end
end
