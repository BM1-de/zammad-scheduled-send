class ScheduledSendUpdateCheck < ActiveRecord::Migration[8.0]
  def self.up
    new.migrate(:up)
  end

  def self.down
    new.migrate(:down)
  end

  def up
    return if !Setting.exists?(name: 'system_init_done')

    UserInfo.ensure_current_user_id do
      Setting.create_if_not_exists(
        title:       'Scheduled Send update check',
        name:        'scheduled_send_update_check',
        area:        'Integration::ScheduledSend',
        description: 'Looks once a day on GitHub for a newer release of Scheduled Send.',
        options:     {},
        state:       true,
        preferences: { permission: ['admin.package'] },
        frontend:    false,
      )
      Setting.create_if_not_exists(
        title:       'Scheduled Send latest release',
        name:        'scheduled_send_latest_release',
        area:        'Integration::ScheduledSend',
        description: 'Latest release found by the update check.',
        options:     {},
        state:       {},
        preferences: { permission: ['admin.package'] },
        frontend:    false,
      )
      Scheduler.create_if_not_exists(
        name:     'Check for a newer release of Scheduled Send.',
        method:   'ScheduledSend::UpdateCheck.run',
        period:   1.day,
        prio:     2,
        active:   true,
        # Due in an hour: Zammad is restarted after the installation by then.
        last_run: 23.hours.ago,
      )
    end
  end

  def down
    Scheduler.where(method: 'ScheduledSend::UpdateCheck.run').destroy_all
    Setting.find_by(name: 'scheduled_send_update_check')&.destroy
    Setting.find_by(name: 'scheduled_send_latest_release')&.destroy
  end
end
