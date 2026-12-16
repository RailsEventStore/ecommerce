# Rails application

[![Build Status](https://github.com/RailsEventStore/cqrs-es-sample-with-res/workflows/rails_application/badge.svg)](https://github.com/RailsEventStore/cqrs-es-sample-with-res/actions/workflows/rails_application.yml)

## Setup

### Postgresql

#### Docker

If you would like to use Docker image with PostgreSQL provided by us,
run `docker-compose up -d`. You're done for this step.

#### Installed in the system

If you have PostgreSQL installed directly in your system and prefer
to use it, create

- `.env.development.local`
  containing:

  ```
  DATABASE_URL=postgresql:///ecommerce_development
  ```

* `.env.test.local` containing:

  ```
  DATABASE_URL=postgresql:///ecommerce_test
  ```

It should would work for most of the cases. If you have more sophisticated setup,
you need to update `DATABASE_URL`.

### Kickstart

- run `make install` to install dependencies, create db, setup schema and seed data
- run `make dev` to start the rails server and tailwindcss watcher

## Testing

- run `make test` to run unit and integration tests
- run `make mutate` to perform mutation coverage

### Architecture checks

Run these independently from `apps/rails_application`:

| Command | Configuration | Checks |
| --- | --- | --- |
| `make architecture` | `config/architecture.yml` | Homegrown namespace boundaries |
| `make archspec` | Root `Archspec.rb` | ArchSpec component dependencies |

ArchSpec uses its native Ruby DSL and does not load the homegrown checker's YAML.
Read-model directories are discovered automatically; process files and the domains
available to Rails boundaries are listed explicitly. Invoice generation owns its
`processes/invoices` helpers. The checkers intentionally retain their different
semantics: namespace prefixes versus indexed definitions and file ownership.

After reviewing violations, `make architecture-baseline` updates the homegrown
checker's `known_violations` in YAML; `make archspec-baseline` updates the root
`archspec_todo.yml`. Neither command updates the other checker's exceptions.

CI runs `architecture` and `archspec` as separate jobs, and both gate release.
`make test` no longer invokes the ArchSpec CLI; the existing homegrown architecture
test remains part of the Rails suite. Run both commands above as well as `make test`
before submitting changes. Baselines are never regenerated automatically in CI.

## Resetting the demo database

Deletes all demo data and reloads the deployed schema and seeds.

Open **Actions → Reset demo database → Run workflow**, select `master`, and
confirm with `res-ecommerce-rails`. Or use GitHub CLI:

```shell
gh workflow run reset_rails_application_db.yml --repo railseventstore/ecommerce --ref master -f confirmation=res-ecommerce-rails
```

Uses the `HEROKU_API_KEY` GitHub secret; no local Heroku credentials are needed.
If the reset fails, check the logs before retrying; maintenance may remain enabled.

## Running the scavenger on the demo

Stream metadata only records what should go: `max_count`, `max_age`, truncation and
soft delete take effect on stored links when the scavenger runs. The demo runs it
with Heroku Scheduler every 10 minutes, outside the web dyno.

The command, run from the repository root as Heroku does:

```shell
cd apps/rails_application && RES_SCAVENGER=1 bundle exec rake res:scavenge EXECUTE=1 SERIALIZER=json POLICY=purge I_UNDERSTAND_GLOBAL_POSITION_GAPS=1
```

- `RES_SCAVENGER=1` lets the task run; without it the scavenger refuses, so the
  web dyno never removes data. Keep it in the command, not in config vars.
- `SERIALIZER=json` matches the serializer of the event store, as the scavenger
  writes `StreamScavenged` events.
- `POLICY=purge` also deletes events no stream links to any more, which an erased
  customer needs. It leaves gaps in global event positions;
  `I_UNDERSTAND_GLOBAL_POSITION_GAPS=1` confirms that.
- Hidden entries are removed 7 days after they were hidden, so a mistaken reset or
  erasure can be undone with `restore_stream` until then.
- A run stops after 5 minutes and the next one resumes where it stopped; a lock keeps
  runs from overlapping.

### Setting it up

1. Deploy the stream retention migrations: merge to `master`, the release phase runs
   `db:migrate`.
2. Check what a run would do, without changing anything:

   ```shell
   heroku run --app=res-ecommerce-rails "cd apps/rails_application && RES_SCAVENGER=1 bundle exec rake res:scavenge SERIALIZER=json POLICY=purge I_UNDERSTAND_GLOBAL_POSITION_GAPS=1"
   ```

3. Add the scheduler add-on:

   ```shell
   heroku addons:create scheduler:standard --app=res-ecommerce-rails
   ```

4. Open it with `heroku addons:open scheduler --app=res-ecommerce-rails`, choose
   **Add Job**, set **Every 10 minutes**, paste the command above and save.
5. After the first scheduled run, check the result:

   ```shell
   heroku logs --app=res-ecommerce-rails --dyno=scheduler
   heroku run --app=res-ecommerce-rails "cd apps/rails_application && RES_SCAVENGER=1 bundle exec rake res:scavenge:status"
   ```

To stop it, delete the job in the scheduler dashboard, or remove the add-on with
`heroku addons:destroy scheduler --app=res-ecommerce-rails`.

## Big Picture

In event-driven architectures, navigation between events and handlers can be 
challenging, so we've created a script that generates two classes:

- `EventToHandlers`
- `HandlerToEvents`

They contain mappings between events and handlers, so it should help you with 
navigation during the development.

The script is called `big_picture.rb`, and you can execute it like this:

```shell
bin/rails r script/big_picture.rb
```

## Process managers

### Release payments when order expired

There's a process manager responsible for dealing with the process of
expiring orders.

It takes the following events as the input:
- Ordering::OrderPlaced
- Ordering::OrderExpired
- Ordering::OrderConfirmed
- Payments::PaymentAuthorized
- Payments::PaymentReleased

When certain conditions are met the process manager return a
`ReleasePayment` command.

### Confirm order when payment successful

Another process manager is responsible for confirming order.
It does it, when a successful payment is detected.
