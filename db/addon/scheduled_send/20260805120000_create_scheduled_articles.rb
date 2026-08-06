class CreateScheduledArticles < ActiveRecord::Migration[8.0]
  # Zammad runs package migrations as `ClassName.up` / `.down` (see
  # app/models/package/migration.rb). ActiveRecord only provides those as
  # instance methods — without these wrappers the call silently disappears into
  # method_missing and the migration is recorded as done without running.
  def self.up
    new.migrate(:up)
  end

  def self.down
    new.migrate(:down)
  end

  def up
    create_table :scheduled_articles do |t|
      t.references :ticket,  null: false
      t.references :article, null: true # set once it has been sent

      t.integer :type_id,   null: false
      t.integer :sender_id, null: false

      t.string :subject,      limit: 3000, null: true
      t.text   :body,         limit: 20.megabytes + 1, null: true
      t.string :content_type, limit: 20, null: false, default: 'text/html'
      t.string :to,           limit: 3000, null: true
      t.string :cc,           limit: 3000, null: true

      t.timestamp :send_at, limit: 3, null: false
      t.string    :state,   limit: 20, null: false, default: 'pending'
      t.boolean   :cancel_on_customer_reply, null: false, default: false
      t.string    :error_message, limit: 3000, null: true

      t.integer   :created_by_id, null: false
      t.integer   :updated_by_id, null: false
      t.timestamps limit: 3, null: false
    end

    add_index :scheduled_articles, %i[state send_at]
  end

  def down
    drop_table :scheduled_articles
  end
end
