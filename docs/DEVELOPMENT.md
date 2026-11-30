# Development

## Do not develop against a production instance

The package adds a database migration and patches application code. Everything
happens on the local throwaway stack described below; production only ever sees
a finished `.zpm`.

## Local Zammad stack

`ddev start` brings up a full Zammad 7 test instance. DDEV is only the
orchestrator — no PHP is involved, the web container stays empty. The services
come from the official Zammad images and are adapted from
[zammad-docker-compose](https://github.com/zammad/zammad-docker-compose):

| Service | Purpose |
| ------- | ------- |
| `zammad-railsserver`, `-scheduler`, `-websocket`, `-nginx`, `-init` | Zammad itself |
| `zammad-postgresql`, `-redis`, `-memcached` | its dependencies |
| `mailpit` | catches every outgoing mail — nothing can reach a real customer |

Elasticsearch is deliberately left out: it costs ~1.5 GB of RAM and Zammad runs
without it.

- Zammad: <https://zammad-scheduled-send.ddev.site:8443>
- Mailpit: <https://zammad-scheduled-send.ddev.site:8026>

Configure Zammad's outgoing mail as SMTP host `mailpit`, port `1025`, no
authentication.

## Loop

The package's Ruby files are bind-mounted into the containers, so editing them
here is enough:

1. Edit the file in this repository.
2. `ddev restart` (or restart just the affected container).
3. Test.

The database table comes from the migration, which only runs when the package is
installed. Build and install it once:

```
bin/build-zpm 0.1.0
ddev exec -s zammad-railsserver rails r "Package.install(file: '/opt/zammad/build/zammad_scheduled_send-0.1.0.zpm')"
```

For the classic frontend the assets have to be recompiled after CoffeeScript
changes; in development mode Sprockets does that on reload.

## Building the package

```
bin/build-zpm 0.1.0
```

Writes `build/zammad_scheduled_send-0.1.0.zpm` with every file listed in the
`files` array of `zammad_scheduled_send.szpm`, base64-encoded.

## Tests

```
bin/test-e2e
```

Eight checks against the running stack: the four REST endpoints, the rejection
of an email without a recipient, and a real delivery — scheduled reply becomes
a `Ticket::Article` at its time and the mail arrives in Mailpit. Everything it
creates is removed again.

RSpec is deliberately absent. The official Docker image is a production image:
`BUNDLE_WITHOUT='test development'`, no `spec/` directory, no test gems, so
Zammad's own spec helpers are not there to build on. Specs would need a full
source checkout — worth doing before a 1.0, not worth faking here.

## Contributing and releases

Development happens in this repository, <https://github.com/BM1-de/zammad-scheduled-send>;
pull requests are welcome. Everything here is public:

- code, comments, commit messages and docs in English
- no customer names, no internal hostnames, no internal ticket numbers
- configuration through Zammad settings or environment, never hardcoded

Releases: bump the version in `zammad_scheduled_send.szpm`, add it to
`CHANGELOG.md` and push a tag `vX.Y.Z`; GitHub Actions builds the `.zpm` and
attaches it. The workflow refuses to run if the tag and the version in the
`.szpm` disagree.
