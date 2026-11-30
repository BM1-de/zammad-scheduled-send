class Controllers::ScheduledSendUpdateControllerPolicy < Controllers::ApplicationControllerPolicy
  permit! :show, to: 'admin.package'
end
