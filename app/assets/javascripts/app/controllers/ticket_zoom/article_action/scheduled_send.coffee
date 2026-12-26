# Scheduled Send — write a reply now, let Zammad deliver it later.
#
# Lives where Zammad's own article actions live and registers through the same
# 'TicketZoomArticleAction' registry, so no core file is patched.

API = '/api/v1/scheduled_articles'

# Zammad's catalogue does not know these strings, so the package brings its own.
# Anything not listed falls through to Zammad's translation.
STRINGS =
  de:
    'Send later':            'Später senden'
    'Send later…':           'Später senden…'
    'Schedule':              'Planen'
    'Cancel':                'Abbrechen'
    'Discard':               'Verwerfen'
    'Edit':                  'Bearbeiten'
    'Send at':               'Senden am'
    'Already scheduled':     'Bereits geplant'
    'Scheduled for':         'Geplant für'
    'Reply scheduled.':      'Antwort geplant.'
    'Scheduled reply discarded.': 'Geplante Antwort verworfen.'
    'Scheduling failed.':    'Planen fehlgeschlagen.'
    'Please pick a point in time.': 'Bitte einen Zeitpunkt wählen.'
    'The chosen time is in the past.': 'Der gewählte Zeitpunkt liegt in der Vergangenheit.'
    'Please write the reply first.': 'Bitte zuerst die Antwort schreiben.'
    'Scheduling works for email replies only.': 'Planen ist nur für E-Mail-Antworten möglich.'
    'Please fill in a recipient in the To field.': 'Bitte im Feld AN einen Empfänger eintragen.'
    'Back in the editor — schedule it again when you are done.': 'Zurück im Editor — nach dem Bearbeiten erneut planen.'

T = (string) ->
  locale = String(App.i18n.get?() or '').split('-')[0]
  table = STRINGS[locale]
  return table[string] if table and table[string]
  App.i18n.translateContent(string)

notify = (type, message) ->
  App.Event.trigger('notify', { type: type, msg: T(message), timeout: 4000 })

formatWhen = (iso) ->
  date = new Date(iso)
  return iso if isNaN(date.getTime())
  date.toLocaleString()

# <input type="datetime-local"> wants local time without a zone: "2026-08-06T14:30".
localInputValue = (date) ->
  pad = (n) -> String(n).padStart(2, '0')
  "#{date.getFullYear()}-#{pad(date.getMonth() + 1)}-#{pad(date.getDate())}" +
    "T#{pad(date.getHours())}:#{pad(date.getMinutes())}"

# Icons come from an external, versioned sprite, so a bare "#icon-pen" resolves
# to nothing. Read the path off an icon already on the page rather than baking
# in a version that changes with every deploy.
icon = (name, extraClass = 'article-action-icon') ->
  use  = document.querySelector('.article-action-icon use')
  href = use?.getAttribute('xlink:href') or use?.getAttribute('href')
  file = if href then href.split('#')[0] else 'assets/images/icons.svg'
  """<svg class="icon icon-#{name} #{extraClass}"><use xlink:href="#{file}#icon-#{name}"></use></svg>"""

# The striped frame is Zammad's, but its orange means "internal, invisible to
# the customer" — the opposite of a reply on its way out. Same pattern, drawn in
# the neutral highlight colour.
injectStyle = ->
  return if document.getElementById('scheduled-send-style')
  style = document.createElement('style')
  style.id = 'scheduled-send-style'
  style.textContent = '.js-scheduledSendArticle .internal-border {' +
    'background: repeating-linear-gradient(45deg,' +
      'var(--border-highlight), var(--border-highlight) 5px,' +
      'transparent 5px, transparent 10px);' +
    'background-size: 14px 14px; background-position: -1px; }' +
    '.js-scheduledSendArticle .js-scheduledSendWhen .icon {' +
      'width: 12px; height: 12px; vertical-align: -1px; margin-right: 3px; }'
  document.head.appendChild(style)

# The dropdown lives in the attribute bar, the text lives in the compose area.
# The registry hook is the supported way to reach that editor, so it is used
# purely to remember the instance per ticket.
editors = {}

cancelEntry = (id, done) ->
  App.Ajax.request(
    type:        'DELETE'
    url:         "#{API}/#{id}"
    processData: true
    success:     done
    error:       -> notify('error', 'Scheduling failed.')
  )

# Editing means pulling the text back into the editor and dropping the scheduled
# copy — the same mental model as taking a letter out of the postbox.
takeBack = (ticket, $scope, entry) ->
  cancelEntry(entry.id, ->
    # Zammad's own way of loading content back into the editor, the event its
    # shared draft modal and reply actions use. Setting only the body would
    # leave the editor on 'note', turning a customer reply into a comment.
    App.Event.trigger('ui::ticket::setArticleType',
      ticket:  { id: ticket.id }
      type:    { name: 'email' }
      article:
        body:    entry.body or ''
        to:      entry.to or ''
        cc:      entry.cc or ''
        subject: entry.subject or ''
      nofocus: false
    )
    notify('success', 'Back in the editor — schedule it again when you are done.')
    renderScheduled(ticket, $scope)
  )

# A pending reply is shown as an article of its own, built from Zammad's markup.
renderScheduled = (ticket, $scope) ->
  injectStyle()
  App.Ajax.request(
    type:        'GET'
    url:         "#{API}?ticket_id=#{ticket.id}"
    processData: true
    success: (data) ->
      pending = (data or []).filter (entry) -> entry.state is 'pending'
      $stream = $scope.find('.ticket-article').first()

      # Nothing to do if the screen already matches — the observer below reacts
      # to our own insert as well, and this stops it looping.
      shown  = $scope.find('.js-scheduledSendArticle').map(-> String($(@).data('id'))).get().sort().join(',')
      wanted = pending.map((e) -> String(e.id)).sort().join(',')
      return if shown is wanted

      $scope.find('.js-scheduledSendArticle').remove()
      return if !pending.length or !$stream.length

      for entry in pending
        do (entry) ->
          $item = $(
            """<div class="ticket-article-item agent js-scheduledSendArticle" data-id="#{entry.id}">
                 <div class="article-content">
                   <div class="js-avatar"></div>
                   <div class="bubble-gap">
                     <div class="internal-border">
                       <div class="textBubble">
                         <div class="bubble-arrow"></div>
                         <div class="textBubble-content">
                           <div class="richtext-content js-scheduledSendBody"></div>
                         </div>
                       </div>
                     </div>
                   </div>
                 </div>
                 <div class="js-article-actions">
                   <div class="article-content article-actions horizontal">
                     <a href="#" class="article-action u-clickable js-scheduledSendEdit">#{icon('pen')}<span class="article-action-name">#{T('Edit')}</span></a>
                     <a href="#" class="article-action u-clickable js-scheduledSendDrop">#{icon('trash')}<span class="article-action-name">#{T('Discard')}</span></a>
                   </div>
                 </div>
                 <a><small class="task-subline js-scheduledSendWhen"></small></a>
               </div>"""
          )

          try
            new App.WidgetAvatar(
              el:        $item.find('.js-avatar')
              object_id: entry.created_by_id
              size:      40
            )
          catch
            $item.find('.js-avatar').remove()

          # Assigned rather than concatenated into the markup: the body is
          # agent-authored HTML and has no business being parsed as template.
          $item.find('.js-scheduledSendBody').html(entry.body or '')
          $item.find('.js-scheduledSendWhen')
            .html("#{icon('clock', 'icon')} #{T('Scheduled for')} #{formatWhen(entry.send_at)}")

          $item.find('.js-scheduledSendEdit').on('click', (event) ->
            event.preventDefault()
            takeBack(ticket, $scope, entry)
          )
          $item.find('.js-scheduledSendDrop').on('click', (event) ->
            event.preventDefault()
            cancelEntry(entry.id, ->
              notify('success', 'Scheduled reply discarded.')
              renderScheduled(ticket, $scope)
            )
          )

          $stream.append($item)
  )

showModal = (ticket, params, suggestion, pending) ->
  html = """<div class="form-group"><label>#{T('Send at')}</label>
            <input type="datetime-local" class="form-control js-scheduledSendAt"
                   value="#{localInputValue(suggestion)}"></div>"""

  if pending.length
    html += """<div class="form-group"><label>#{T('Already scheduled')}</label>"""
    for entry in pending
      html += """<div class="js-scheduledSendRow" data-id="#{entry.id}">#{formatWhen(entry.send_at)}
                 <a href="#" class="js-scheduledSendCancel">#{T('Discard')}</a></div>"""
    html += '</div>'

  new App.ControllerModal(
    head:          T('Send later')
    contentInline: html
    buttonSubmit:  T('Schedule')
    buttonCancel:  T('Cancel')
    small:         true
    shown:         true
    onSubmit: ->
      modal = @
      value = modal.el.find('.js-scheduledSendAt').val()
      return notify('error', 'Please pick a point in time.') if !value

      when_ = new Date(value)
      return notify('error', 'Please pick a point in time.') if isNaN(when_.getTime())
      return notify('error', 'The chosen time is in the past.') if when_ <= new Date()

      App.Ajax.request(
        type:        'POST'
        url:         API
        processData: true
        data: JSON.stringify(
          ticket_id:    ticket.id
          type_id:      params.type_id
          sender_id:    params.sender_id
          subject:      params.subject
          body:         params.body
          content_type: params.content_type or 'text/html'
          to:           params.to
          cc:           params.cc
          send_at:      when_.toISOString()
          # Consumes the shared draft, exactly as sending immediately does.
          shared_draft_id: params.shared_draft_id
        )
        success: ->
          notify('success', 'Reply scheduled.')
          modal.close()
          # Clear the editor, otherwise the same text sits there ready to be
          # sent a second time.
          App.Event.trigger('ui::ticket::taskReset', { ticket_id: ticket.id })
          $scope = $('.content.active')
          renderScheduled(ticket, $scope) if $scope.length
        error: (xhr) ->
          response = xhr.responseJSON or {}
          notify('error', response.error or 'Scheduling failed.')
      )
    onShown: ->
      modal = @
      modal.el.find('.js-scheduledSendCancel').on('click', (event) ->
        event.preventDefault()
        id = $(event.currentTarget).closest('.js-scheduledSendRow').data('id')
        cancelEntry(id, ->
          notify('success', 'Scheduled reply discarded.')
          modal.el.find(".js-scheduledSendRow[data-id=\"#{id}\"]").remove()
        )
      )
  )

openDialog = (ticket) ->
  editor = editors[ticket.id]
  return notify('error', 'Please write the reply first.') if !editor?.ui
  return notify('error', 'Scheduling works for email replies only.') if editor.type isnt 'email'

  params = editor.ui.params()
  return notify('error', 'Please write the reply first.') if !params.body or !String(params.body).trim()
  # Merely switching the article type to email leaves To empty — only the reply
  # action fills it. Sending would silently go nowhere.
  return notify('error', 'Please fill in a recipient in the To field.') if !params.to or !String(params.to).trim()

  suggestion = new Date(Date.now() + 60 * 60 * 1000)
  App.Ajax.request(
    type:        'GET'
    url:         "#{API}?ticket_id=#{ticket.id}"
    processData: true
    success: (data) ->
      showModal(ticket, params, suggestion, (data or []).filter (e) -> e.state is 'pending')
    error: ->
      showModal(ticket, params, suggestion, [])
  )

injectMenuEntry = ($el, ticket) ->
  return if !ticket
  return if ticket.editable and !ticket.editable()
  return if ticket.currentView() isnt 'agent'

  $menu  = $el.find('.js-submitDropdown .dropdown-menu')
  $entry = $("""<li class="js-scheduledSendMenu" role="menuitem">#{T('Send later…')}</li>""")

  if $menu.length
    return if $menu.find('.js-scheduledSendMenu').length
    $menu.prepend($entry)
    $menu.prepend("""<li class="dropdown-header" role="menuitem">#{T('Schedule')}</li>""")
  else
    # Without macros and shared drafts the template renders a plain button and
    # no dropdown at all.
    $button = $el.find('.js-submit')
    return if !$button.length or $el.find('.js-scheduledSendMenu').length
    $entry = $("""<a href="#" class="js-scheduledSendMenu">#{T('Send later…')}</a>""")
    $button.after($entry)

  $entry.on('click', (event) ->
    event.preventDefault()
    openDialog(ticket)
  )

# The attribute bar has no registry, so its render is wrapped at runtime — a
# wrapper rather than a subclass, so it survives another package touching the
# same class.
patchAttributeBar = ->
  return false if !App.TicketZoomAttributeBar
  proto = App.TicketZoomAttributeBar.prototype
  return true if proto.scheduledSendPatched

  original = proto.render
  proto.render = ->
    result = original.apply(@, arguments)
    try
      if @ticket
        injectMenuEntry(@el, @ticket)
        $scope = @el.closest('.content')
        renderScheduled(@ticket, $scope) if $scope.length
    catch e
      console.error("ScheduledSend: #{e.message}")
    result
  proto.scheduledSendPatched = true
  true

currentTicket = ->
  match = String(location.hash or '').match(/#ticket\/zoom\/(\d+)/)
  return null if !match
  try
    App.Ticket.find(parseInt(match[1], 10))
  catch
    null

sweep = ->
  return if !App.Ticket
  ticket = currentTicket()
  return if !ticket
  $scope = $('.content.active')
  $scope = $('.content').first() if !$scope.length
  return if !$scope.length
  try
    injectMenuEntry($scope, ticket)
    renderScheduled(ticket, $scope)
  catch e
    console.error("ScheduledSend: #{e.message}")

class ScheduledSend
  # action() MUST return the list it was handed: article_actions.coffee does
  # "actions = config.action(actions, ...)" in a loop over the sorted keys, so
  # returning anything else discards every action registered before this one.
  @action: (actions, ticket, article, ui) ->
    actions

  # Returning false aborts the chain — "return if !config.perform".
  @perform: (articleContainer, type, ticket, article, ui) ->
    true

  @setArticleTypePost: (type, ticket, ui) ->
    return if !ticket
    editors[ticket.id] = { ui: ui, type: type }

App.Config.set('900-ScheduledSend', ScheduledSend, 'TicketZoomArticleAction')

# Wrapping render() only covers bars drawn from now on, and this file is
# evaluated before lib/, where App.Event lives — so the boot code runs as a
# Zammad plugin. App.Plugin instantiates everything registered under 'Plugins'
# once the app is up, and again after every login, which is exactly when the
# patch has to sit.
class ScheduledSendBoot
  constructor: ->
    patchAttributeBar()
    sweep()

    App.Event.bind('ui:rerender', sweep, 'scheduled-send')
    $(window).on('hashchange', -> setTimeout(sweep, 800))

    # 'ui:rerender' does not reliably fire for the initial ticket render, so
    # also react whenever the article stream changes.
    if window.MutationObserver
      timer = null
      new MutationObserver(->
        clearTimeout(timer)
        timer = setTimeout(sweep, 400)
      ).observe(document.body, { childList: true, subtree: true })

App.Config.set('scheduled_send', ScheduledSendBoot, 'Plugins')
