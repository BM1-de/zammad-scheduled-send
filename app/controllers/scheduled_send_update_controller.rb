class ScheduledSendUpdateController < ApplicationController
  prepend_before_action :authenticate_and_authorize!

  # GET /api/v1/scheduled_send/update — newer release for the admin package page.
  def show
    render json: ScheduledSend::UpdateCheck.info
  end
end
