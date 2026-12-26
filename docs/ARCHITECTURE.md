# Architecture

## Principle: patch as little as possible

Zammad's codebase moves fast, and a package that overwrites core files breaks on
the next minor release. Everything here is therefore either a *new* file or a
monkey patch that adds behaviour without replacing an existing method body.

## Backend

### Data model

A scheduled reply is kept out of the ticket until it is due. `ScheduledArticle`
holds everything needed to materialise a `Ticket::Article` later:

| Column                     | Purpose                                              |
| -------------------------- | ---------------------------------------------------- |
| `ticket_id`                | target ticket                                        |
| `type_id`, `sender_id`     | article type/sender, mirrors `Ticket::Article`       |
| `subject`, `body`          | content, `content_type` decides text/html            |
| `to`, `cc`                 | recipients                                           |
| `send_at`                  | when it should go out (UTC)                          |
| `state`                    | `pending` → `sent` / `canceled` / `failed`           |
| `cancel_on_customer_reply` | drop the scheduled reply if the customer writes first |
| `article_id`               | back-reference once it has been sent                 |
| `error_message`            | last failure reason                                  |

### Delivery

`ScheduledArticleSendJob` is enqueued with `set(wait_until: send_at)`. When it
runs it re-reads the record and aborts unless the state is still `pending` — the
database is the single source of truth, not the queue. That way cancelling or
rescheduling never has to hunt down a `Delayed::Job` row.

Once due, the job creates a normal `Ticket::Article`. Zammad's own
`Ticket::Article::EnqueueCommunicateEmailJob` concern then picks it up and
`TicketArticleCommunicateEmailJob` performs the actual SMTP delivery. The
package does not touch mail sending at all.

The article is created inside `Transaction.execute` and as the scheduling
agent (`UserInfo.with_user_id`). A background job has no request that commits
Zammad's transaction for it: without the block, triggers and notifications for
the new article wait in the worker thread's event buffer until an unrelated job
happens to commit one, which can be hours later. Running as the author records
the resulting ticket changes as theirs. The author still gets Zammad's update
notification: Zammad only skips notifying the person who made a change when it
comes in through the web interface, which reads well as a delivery receipt.

### Cases that must not be forgotten

- Ticket was merged or deleted between scheduling and sending
- Ticket was closed in the meantime — send anyway, or cancel? (configurable)
- Customer replied first and `cancel_on_customer_reply` is set
- The scheduling agent lost access to the group, or was deactivated
- `send_at` lies in the past because the queue was stalled (Zammad down,
  worker backlog) — send immediately, but record the delay
- Time zone: `send_at` is stored in UTC, entered in the agent's local zone

## Frontend

`app/assets/javascripts/app/controllers/ticket_zoom/article_action/scheduled_send.coffee`
sits where Zammad's own ten article actions sit and is picked up by the
`require_tree` in Zammad's asset manifest.

Three Zammad mechanisms carry it, none of which patch a core file:

- **`TicketZoomArticleAction`** — the registry the built-in article actions use.
  Here it remembers the open editor per ticket and hooks `validation()`, which
  `ArticleNew.validate()` calls on every *Update*. `action()` must return the
  list it was handed; returning anything else discards every action registered
  before it.
- **`Plugins`** — `App.Plugin` instantiates everything registered there once the
  app is up and again after each login. The boot code lives there because this
  file is evaluated before `lib/`, where `App.Event` is defined.
- **`ui::ticket::setArticleType`** — the event the shared draft modal and the
  reply actions use to load content back into the editor, including type,
  recipient and subject.

*Edit* on a scheduled reply loads it into the editor and leaves the entry
pending. A marker in `localStorage` (ticket id to entry id) records that the
editor holds it; it survives a reload, as the editor content does through the
taskbar. While the marker is set, `validation()` returns false on *Update* and
opens a dialog instead: *Save* writes the editor content and the chosen time
into the entry (`PUT`), *Send now* does the same with `send_at` set to now, so
the model enqueues the delivery job at once. Without this, *Update* sent the
edited text immediately. An empty editor or a switch to a note clears the
marker and lets the submit through. `PUT` refuses entries that are no longer
pending.

The *Scheduled* sidebar tab is registered under **`TicketZoomSidebar`**, the
registry of Zammad's own tabs, and draws its counter with Zammad's
`generic/sidebar_tabs_item` view. It makes no request of its own: the stream
rendering triggers `scheduled_send:list` with the entries it fetched, and the
tab redraws only when they differ, since its own redraw would otherwise trip
the stream observer into another fetch.

The attribute bar has no registry, so `App.TicketZoomAttributeBar.prototype.render`
is wrapped at runtime — a wrapper rather than a subclass, so it survives another
package touching the same class.

### Desktop view

The Vue desktop view under `/desktop` has no registry for the actions of the
*Update* split button – adding one there would mean replacing a core file. Its
ticket sidebar, however, loads every plugin file in
`TicketSidebar/plugins/` via `import.meta.glob`, and the sidebar context carries
the ticket form. `plugins/scheduled-send.ts` registers a sidebar that

- reads the open reply from `form.values.article` (type, To, CC, subject,
  body including signature) and posts it to the same REST endpoint,
- closes the reply the way *discard* does: reset the `article` group and run
  the form updater, which then reports `newArticlePresent: false`,
- takes a reply back by writing its values into the `article` group; the form
  updater opens the reply panel again. The desktop view has no hook into the
  *Update* submit, so here the entry is discarded on *Edit* and the
  notification says that *Update* now sends at once.

The endpoint accepts `type` and `sender` by name, since the desktop view does
not know their ids. Strings come from `i18n/scheduled_send.de-de.po`, which
Zammad's translation sync picks up. Shared drafts are not consumed from the
desktop view yet.

## Packaging

A Zammad package is a JSON file (`.szpm` in source form, `.zpm` when built) that
carries metadata plus every shipped file base64-encoded in a `files` array. See
[seven-io/zammad](https://github.com/seven-io/zammad) for a real-world example
and the [packages tutorial](https://community.zammad.org/t/packages-tutorial/12079)
for the workflow. There is no official build toolchain — `bin/build-zpm` in this
repo assembles the file list.

## Running on Docker

A package installation of Zammad has node, a single application root and no
separate web server container. The official Docker image has none of the three,
and the installer reports success either way — which is why the README leads
with a warning.

**No JavaScript runtime.** The image is a production image: precompiled,
fingerprinted assets and no node, no node_modules. CoffeeScript cannot be
compiled there, so the frontend never reaches the browser. A derived image with
node and pnpm costs about 350 MB; [`.ddev/Dockerfile.zammad`](../.ddev/Dockerfile.zammad) shows one.

**One application root per container.** `Package.install` writes into the
container it runs in. If the scheduler does not have the files, its background
worker dies with `uninitialized constant ScheduledArticleSendJob` the moment a
reply comes due — and, with a restart policy that gives up, stays dead.

**nginx serves its own copy of `public/assets`.** Recompiling in the railsserver
is invisible to the browser unless that directory is a volume shared by both.

Since 0.2.0 the package ships desktop view files too, so the full
`assets:precompile` including the vite build is needed.
