Zammad::Application.routes.draw do
  api_path = Rails.configuration.api_path

  match "#{api_path}/scheduled_articles",     to: 'scheduled_articles#index',   via: :get
  match "#{api_path}/scheduled_articles",     to: 'scheduled_articles#create',  via: :post
  match "#{api_path}/scheduled_articles/:id", to: 'scheduled_articles#update',  via: :put
  match "#{api_path}/scheduled_articles/:id", to: 'scheduled_articles#destroy', via: :delete
  match "#{api_path}/scheduled_articles/:id/import_attachments", to: 'scheduled_articles#import_attachments', via: :post
  match "#{api_path}/scheduled_send/update",  to: 'scheduled_send_update#show', via: :get
end
