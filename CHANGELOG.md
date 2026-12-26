# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

- Security: the HTML of a scheduled reply is sanitized when it is saved
- Security: scheduled replies are accessible to agents of the ticket only.
  Before, customers with a login could read, change, discard and create them on
  their own tickets through the API
- Attachments are scheduled along with the reply, listed with it, loaded back
  into the editor on *Edit* and sent. Before, they were dropped without a
  warning and the reply went out without them
- Files no longer stay in the editor's upload cache after scheduling, from
  where they went out unseen with the next reply
- Images inside the text are sent as inline attachments
- Classic view: *Scheduled* tab in the ticket sidebar listing the waiting
  replies with send time, recipient and subject, with a counter
- Classic view: *Edit* on a scheduled reply keeps it scheduled. *Update* then
  asks whether to save the changes into the scheduled reply (time adjustable)
  or send it now. Before, *Edit* discarded the schedule and a plain *Update*
  sent the reply immediately
- Desktop view: the notification after *Edit* says that the schedule is gone
  and *Update* sends at once
- Editing a scheduled reply that is no longer pending is refused
- Fix: triggers and agent notifications for a scheduled reply now run when it
  is sent. Before, they waited until another background job committed a
  transaction in the same worker

## 0.3.0 – 2026-11-30

- Update check: once a day the package looks for a newer release on GitHub;
  the admin package page (System → Packages) then shows "Update to x.y.z" next
  to the installed version, linked to the release. Can be switched off
- `zammad run rake scheduled_send:update` installs the latest release from
  GitHub and finalizes it; `ScheduledSend::UpdateCheck.install_latest` installs
  it without the build, e.g. right before a Zammad update
- Package metadata names the vendor and links the repository

## 0.2.0 – 2026-11-30

- New desktop view (`/desktop`): *Send later* as a ticket sidebar tab – schedule
  the email reply being written, list, edit and discard scheduled replies
- The endpoint accepts the article type and sender by name
- German translations as a `.po` file for Zammad's translation sync

## [0.1.1] — 2026-08-07

### Changed

- Installation instructions corrected against a real package installation of
  Zammad 7.0.2: the follow-up step is `zammad:package:post_install`, which runs
  the migrations and the asset build together, and a service restart is
  required — without it the routes stay unknown and the package does nothing.
  The Docker caveats apply to Docker only; a package installation has node and
  a single application root.

### Added

- Frontend: a "Send later…" entry in the dropdown next to Update, opening a
  dialog with a time picker and a list of pending replies that can be called
  back. The attribute bar has no registry, so its render is wrapped at runtime
  rather than subclassed — a wrapper survives another package touching the same
  class. The editor instance is picked up through Zammad's own
  `TicketZoomArticleAction` registry. No core file is patched.
- The UI is a CoffeeScript file in Zammad's asset pipeline, like any other
  package, with the boot code registered under the `Plugins` registry.
  Installing on Docker therefore needs an image with node —
  `.ddev/Dockerfile.zammad` shows how.
- A scheduled reply appears in the ticket as an article of its own, built from
  Zammad's existing markup: `is-internal` plus `.internal-border` gives the
  dashed frame that already marks a note, with "Edit · Cancel" as article
  actions and "Scheduled for …" as the subline. Edit pulls the text back into
  the editor and drops the scheduled copy.
- German translations for the package's own strings.

- Scheduling a point in time in the past is rejected on create. An entry whose
  time passes while Zammad is down still goes out afterwards rather than
  expiring, so the validation only applies when it is created.

### Fixed

- A shared draft was left behind when scheduling from it. Sending immediately
  consumes the draft — scheduling now does the same, mirroring
  `TicketsController#handle_shared_draft` including the check that the draft
  belongs to the ticket. Otherwise the reply existed twice: once scheduled,
  once still sitting in the drafts.

- Reject scheduling an email without a recipient. Switching the article type to
  email leaves Zammad's To field empty — only the reply action fills it — so the
  job created an article that could never be delivered and still marked itself
  sent. Now the model refuses it and the editor says why.

### Added

- Project scaffold: package metadata, migration, model, job, controller and
  routes as a skeleton.
- DDEV-based Zammad 7 test stack with Mailpit, plus development scripts.
- Verified end to end on Zammad 7.1.2: a scheduled reply is picked up at its
  `send_at`, materialised as a `Ticket::Article` and delivered by Zammad's own
  mail pipeline.

### Fixed

- Package name must `underscore()` to the `db/addon` directory name, otherwise
  the migration is never found.
- Migrations need class-level `self.up` / `self.down`: Zammad calls
  `ClassName.up`, and without them the call vanishes into `method_missing`
  while the migration is still recorded as done.
- `Package.install` does not run migrations — `Package.migration_execute` does.
