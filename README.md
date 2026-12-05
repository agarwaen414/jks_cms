# JKS CMS

JKS Digital's content management system: our own install of
[Mishka CMS](https://github.com/mishka-group/mishka_cms), an open-source real-time CMS built on
Elixir, Phoenix LiveView and Ash. One install runs many websites: each site has its own domain,
languages, users and content, and pages publish from the browser without a redeploy.

This repository is a copy of the upstream `mishka_cms` application with our own migrations,
configuration and deployment. The CMS engine and its extensions are Hex packages listed in
`mix.exs`; we don't modify them here.

- **Using the CMS:** [Mishka CMS documentation](https://mishka.tools/cms/docs)
- **Deploying:** [deploy/oracle/README.md](deploy/oracle/README.md)
- **Agent and contributor rules:** [AGENTS.md](AGENTS.md)

## What differs from upstream

| Change | Where | Why |
|---|---|---|
| Migrations are committed | `priv/repo/migrations`, `priv/resource_snapshots` | Upstream leaves them out of git because each install generates its own. The Docker build fails without them. |
| Oban migration added by hand | `priv/repo/migrations/20000101000000_add_oban.exs` | `mix ash.codegen` doesn't create Oban's tables. Without them the app crashes on boot. |
| Database TLS is a switch | `config/runtime.exs`, `DATABASE_SSL` | Off for the Postgres container on our VM, on for a hosted database like Neon. |
| Production stack | `deploy/oracle/` | Docker Compose with Caddy (HTTPS), the app and Postgres on one Oracle Cloud Always Free VM. |

Keep this table current when you change something upstream also has. It's what you check when an
upstream merge conflicts.

## Local development

You need Erlang 29.1.2 and Elixir 1.20.5 (see `.tool-versions`; `asdf install` sets them up),
PostgreSQL, and [bun](https://bun.sh).

```bash
git clone https://github.com/agarwaen414/jks_cms.git && cd jks_cms
mix deps.get && mix assets.setup
mix ecto.create && mix ash.migrate
mix assets.build && mix phx.server
```

Open <http://localhost:4000>, and the install wizard creates the master admin and the first site.
To fill a development database with sample sites and content, run
`mix run priv/repo/dev_seeds.exs`.

**Don't run** `mix oban.install` or `mix dev_reset`, which upstream's README mentions. The
migrations are already committed, so `oban.install` would create a duplicate Oban migration, and
`dev_reset` regenerates every migration from scratch.

### Changing the database schema

When a package upgrade or a change to `ash_domains` in `config/config.exs` changes the resources,
generate a migration and commit it together with its snapshots:

```bash
mix ash.codegen <short_description>
git add priv/repo/migrations priv/resource_snapshots
```

The Docker build runs `mix ash.codegen --check` and fails if you forget.

### Building the production image locally

With Docker or Podman (Podman needs at least 6 GiB of VM memory, or the build gets killed):

```bash
podman build -t jks_cms:latest .
```

## Deploying

Production runs on one Oracle Cloud Always Free arm64 VM. The image is built on the VM itself, so
there is no registry and no CI secrets. For first-time setup, follow
[deploy/oracle/README.md](deploy/oracle/README.md). It covers creating the VM, firewall rules, DNS,
secrets, backups and restores.

To deploy a new commit, push it to `main`, then on the VM:

```bash
~/jks_cms/deploy/oracle/deploy.sh
```

### Environment variables

`deploy/oracle/init-env.sh` generates all of these into `deploy/oracle/.env`.

| Variable | Required | Purpose |
|---|---|---|
| `DATABASE_URL` | yes | `ecto://user:pass@host/db` |
| `DATABASE_SSL` | no | `true` for a hosted database (Neon, Supabase) |
| `SECRET_KEY_BASE` | yes | Signs and encrypts cookies |
| `TOKEN_SIGNING_SECRET` | yes | Signs auth tokens |
| `SESSION_SIGNING_SALT` | yes | Session cookie salt |
| `MISHKA_SETUP_TOKEN` | first run | Required to open `/install?token=…` and create the master user |
| `CODE_SIGNING_KEY` | recommended | Signs the code stored in pages so code injected straight into the database never runs. **Don't lose it:** without it, existing page code stops running until it's re-signed with `mix mishka.resign_code`. |
| `PAGE_CODE` | no | `off` blocks everyone from writing new page code |
| `MISHKA_DATA_DIR` | set in the image | `/app/mishka_data`: uploads, Mnesia and extensions. **Must be on a persistent volume.** |
| `TRUSTED_PROXY_RANGES` | no | Proxy IP ranges whose `X-Forwarded-For` is trusted. Defaults to Cloudflare's. |

## Updating from upstream

`upstream` is the Mishka repository:

```bash
git remote add upstream https://github.com/mishka-group/mishka_cms.git   # once
git fetch upstream
git checkout -b update-upstream
git merge upstream/main
```

- **README.md conflicts:** keep ours with `git checkout --ours README.md`. Upstream's current
  README is [on GitHub](https://github.com/mishka-group/mishka_cms#readme).
- **Package versions changed:** run `mix deps.get`, then `mix ash.codegen upgrade_<version>` if
  the resources changed, and commit the result.
- Run the tests and build the image before merging into `main`.

Release notes for each Mishka version are on the
[Mishka blog](https://mishka.tools/blog) and in [CHANGELOG.md](CHANGELOG.md).

## License

Mishka CMS is © Mishka Group contributors and licensed under the
[Apache License 2.0](LICENSE). This repository keeps that license and its notices
([LICENSES/](LICENSES/), [REUSE.toml](REUSE.toml)). JKS Digital's changes are distributed under the
same license.
