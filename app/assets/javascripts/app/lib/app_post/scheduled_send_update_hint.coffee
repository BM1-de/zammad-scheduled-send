# Shows a newer release of Scheduled Send on the admin package page,
# next to the installed version, like Zammad's own update badge.
do ->
  controller = App.Config.get('Packages', 'NavBarAdmin')?.controller
  return if !controller

  render = controller::render
  controller::render = ->
    result = render.apply(@, arguments)
    item   = _.findWhere(@packages || [], name: 'ScheduledSend')
    return result if !item

    @ajax(
      id:    'scheduled_send_update'
      type:  'GET'
      url:   "#{@apiPath}/scheduled_send/update"
      success: (data) =>
        return if !data.update_available

        cell = @$("tr[data-id='#{item.id}'] td").eq(1)
        return if cell.find('.js-scheduledSendUpdate').length

        badge = $('<a class="badge badge--closed js-scheduledSendUpdate" target="_blank" rel="noopener noreferrer"></a>')
          .attr('href', data.url)
          .attr('title', App.i18n.translatePlain('Release notes'))
          .text(App.i18n.translatePlain('Update to %s', data.latest))
        cell.append(' ').append(badge)
      error: ->
    )
    result
