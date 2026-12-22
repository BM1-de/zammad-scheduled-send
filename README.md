# Zammad Scheduled Send

A Zammad package that lets agents write a reply now and have Zammad send it at a
later point in time — the "send later" feature that Zammad itself does not offer
([feature request open since 2020](https://community.zammad.org/t/schedule-an-email-to-send/12015)).

> **Status: working prototype.** Scheduling a reply and having it delivered at
> the chosen time is verified end to end on Zammad 7.1.2 (classic interface)
> and 7.3 (classic interface and new desktop view). Attachments and recurring
> schedules are not supported yet. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
> for the design.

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

The ticket sidebar has a *Scheduled* tab (clock icon) as well. It lists the
waiting replies with send time, recipient and subject, and its counter shows how
many there are, so the time is visible without scrolling to the end of the
thread.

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

- Zammad 7.0 or later — tested on 7.0.2 and 7.3.1 (Debian package) and 7.1.2
  (Docker)
- The classic interface gets the full feature set. The Vue desktop view under
  `/desktop` has a sidebar tab instead, see below and
  [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

The frontend is a CoffeeScript file in Zammad's asset pipeline, like any other
package, so it is compiled during installation.

## In the new desktop view

The desktop view (`/desktop`) has no place for extra actions next to *Update*,
so there *Send later* is a tab of its own in the ticket sidebar (clock icon):
write the email reply, open the tab, pick the time – *In one hour*, *Tomorrow
8:00* or any date – and click *Schedule*. The reply closes, the tab lists it
with *Edit* (back into the editor) and *Discard*; the badge shows how many
replies are waiting. *Edit* removes the schedule there: after editing, *Update*
sends the reply at once, so schedule it again from the tab.

## Installation

Download the `.zpm` from the
[releases page](https://github.com/BM1-de/zammad-scheduled-send/releases),
install it, run the post-install step, restart Zammad:

```
zammad run rake zammad:package:install /path/to/zammad_scheduled_send-0.3.0.zpm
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
two steps follow on the server. To build the `.zpm` from source instead of
downloading it: `bin/build-zpm 0.3.0`.

### Updates

Once a day the package asks GitHub for the latest release. If it is newer,
*Manage → System → Packages* shows *Update to x.y.z* next to the installed
version, linked to the release. The request carries no data, GitHub sees the
server's IP address. To install the new release:

```
zammad run rake scheduled_send:update
systemctl restart zammad
```

The task downloads the release, installs it and runs `post_install`; when the
package is up to date it does nothing. Together with a Zammad update, install
it first without the build – `zammad run rails r "ScheduledSend::UpdateCheck.install_latest"`
– and let the Zammad update compile the assets once; an apt
`DPkg::Pre-Install-Pkgs` hook can run that line whenever a `zammad_*.deb` is
installed. To switch the daily check off:

```
zammad run rails r "Setting.set('scheduled_send_update_check', false)"
```

### Docker

> **On Docker the installation succeeds but the feature stays invisible** unless
> three things are in place. There is no error message for this.

- an image with node — the official one has no JavaScript runtime, so the asset
  build cannot run. [`.ddev/Dockerfile.zammad`](.ddev/Dockerfile.zammad) is a working starting point.
- the package installed in *every* Zammad container, not just one
- `public/assets` shared between the railsserver and the nginx container

Why each of them is needed: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#running-on-docker).

## Removal

```
zammad run rake zammad:package:uninstall /path/to/zammad_scheduled_send-0.3.0.zpm
zammad run rake zammad:package:post_install
systemctl restart zammad
```

This drops the `scheduled_articles` table, and with it any reply that was still
waiting.

## License

AGPL-3.0-or-later, matching Zammad itself. See [LICENSE](LICENSE).

<!-- bm1-verweise:start -->

## More from BM1

| Project | Purpose |
| ------- | ------- |
| [Zammad ↔ Odoo](https://github.com/BM1-de/zammad-odoo) | Link tickets to Odoo contacts, projects, tasks and sales orders |
| [Zammad Single Tab](https://github.com/BM1-de/zammad-single-tab) | Open ticket links in an existing Zammad tab |
| [Zammad MCP server](https://github.com/BM1-de/zammad-mcp) | Manage ticket replies, shared drafts and scheduled messages with AI assistants |

## About BM1

<a href="https://bm1.de"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/bm1/logo-bm1-negativ.svg"><img src="docs/bm1/logo-bm1.svg" alt="BM1" width="180"></picture></a>

Built and maintained by [BM1](https://bm1.de), Baumgärtner Marketing GmbH from
Bayreuth, Germany. Our agency specializes in [websites](https://bm1.de/websites/),
[web development](https://bm1.de/webentwicklung/), [SEO](https://bm1.de/seo/)
and [custom digital solutions](https://bm1.de/digitale-spezial-themen/).
We use Zammad every day and build the features we miss. If you need help with
Zammad, a website or a custom integration, [talk to us](https://bm1.de/kontakt/).

<!-- bm1-verweise:end -->
