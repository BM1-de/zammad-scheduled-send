# Zammad Scheduled Send

A Zammad package that lets agents write a reply now and have Zammad send it at a
later point in time — the "send later" feature that Zammad itself does not offer
([feature request open since 2020](https://community.zammad.org/t/schedule-an-email-to-send/12015)).

> **Status: working prototype.** Scheduling a reply from the ticket editor and
> having it delivered at the chosen time is verified end to end on Zammad
> 7.1.2. Attachments, recurring schedules and the new Vue desktop view are not
> supported yet. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the design.

## What it looks like

**Send later…** sits in the dropdown next to *Update*, above Draft and Macros.
Nothing is added to the compose area — the control only appears when it is
asked for.

![The Send later entry in the Update dropdown](docs/screenshot-menu.png)

It opens a dialog with a time picker, defaulting to an hour from now, and lists
replies that are already waiting so they can be called back.

![The scheduling dialog with the time picker](docs/screenshot-dialog.png)

A reply that has not gone out yet then sits in the thread like any other
message, framed to say it is not final, with the time it is due underneath and
the two actions that matter on it.

![A scheduled reply in the ticket](docs/screenshot.png)

## Why

Agents often finish an answer outside business hours, at night or on weekends,
but the customer should not receive it at 23:40. Today the only options are
keeping a draft and remembering to send it, or building a workaround out of
custom fields and scheduler jobs. This package adds the missing piece.

## How it works

A scheduled reply is **not** stored as a ticket article. It lives in its own
table until the moment it is due; only then does the package create the real
`Ticket::Article`, which Zammad delivers through its regular mail pipeline.

That ordering matters: an article created upfront would already appear in the
ticket, count towards SLA and fire triggers, long before the customer ever sees
it.

## Requirements

- Zammad 7.0 or later — tested on 7.0.2 (Debian package) and 7.1.2 (Docker)
- The classic desktop interface. The new Vue desktop view under `/desktop` is
  not supported — see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

The frontend is a CoffeeScript file in Zammad's asset pipeline, like any other
package, so it is compiled during installation.

## Installation

Build the package, install it, run the post-install step, restart Zammad:

```
bin/build-zpm 0.1.0
zammad run rake zammad:package:install /path/to/zammad_scheduled_send-0.1.0.zpm
zammad run rake zammad:package:post_install
systemctl restart zammad
```

`post_install` is the step the installer itself points to — it runs the package
migrations *and* compiles the assets. Verified on a Debian package installation
of Zammad 7.0.2.

**The restart is not optional.** Until the services are restarted the running
processes do not know the new routes, and the package sits there doing nothing —
`/api/v1/scheduled_articles` answers 404 rather than 403.

The package can also be uploaded under *Manage → System → Packages*; the same
two steps follow on the server.

### Docker

A Docker installation needs three things a package installation gives you for
free:

- **an image with node.** The official image ships precompiled assets and no
  JavaScript runtime, so the asset build cannot run. `Dockerfile.example`
  derives from the official image and adds node and pnpm, about 350 MB.
- **installation in every Zammad container.** Each has its own `/opt/zammad`,
  and the installer only writes into the one it runs in. A scheduler without the
  package files dies with `uninitialized constant ScheduledArticleSendJob` the
  moment a reply comes due.
- **a shared `public/assets`** between the railsserver and the nginx container,
  which otherwise keeps serving the assets baked into its own image.

## Removal

```
zammad run rake zammad:package:uninstall /path/to/zammad_scheduled_send-0.1.0.zpm
zammad run rake zammad:package:post_install
systemctl restart zammad
```

This drops the `scheduled_articles` table, and with it any reply that was still
waiting.

## License

AGPL-3.0-or-later, matching Zammad itself. See [LICENSE](LICENSE).
