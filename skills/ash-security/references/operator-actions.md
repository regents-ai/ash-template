# Operator actions

An operator changes data outside a customer's own journey. Use the application's
authorized operator identity for a specific task. A release command or staff page
does not grant permission to act on production.

## Staff access

Ash Template protects `/admin/errors` and `/admin/messages` with
`RegentPrivy.Owners` and `AshTemplateWeb.ErrorsAdmin`. The allowlist comes from
the application's `:admins` setting. Resolve the account from its verified
session. Return the ordinary not-found page for other visitors. Check the
session again on navigation, events, messages and background results.

## Authority lives on the resource

- Every staff or operator read and write is an Ash action behind a domain code
  interface, run with an actor.
- The action's policy names the actor it admits: `actor_attribute_equals(:role, :system)`
  for a release command (run as `AshTemplate.Actors.System`), and the staff actor's
  role for a staff page.
- The plug in front of a staff page only decides who sees it. It is never the only
  place authority lives.
- Use `RegentAgents.Checks.Admin` for the template's staff actor and a
  narrowly scoped policy for system commands. Keep authorization enabled.

## Release commands

The template's own are the model: `AshTemplate.Release.room_reports/0` and
`remove_room_message/2` (`platform/rel/overlays/bin/room-reports` and
`remove-room-message`): an operator reads reported room messages and removes one, through
actions only the system actor may run (`AshTemplate.Rooms.Moderation`).

- Each command is one `Release.<command>/n` function run through
  `with_release_repo/1`, which loads the app and starts only the database connection.
  Never `Application.ensure_all_started(@app)` for a one-off command: that starts the
  web server, readers and jobs beside the running site.
- It calls domain code interfaces with `actor: %AshTemplate.Actors.System{}`, which the
  policy admits (the `:remove` bypass in `platform/lib/ash_template/rooms/message.ex`).
- It has one named script in `rel/overlays/bin/`, which takes its arguments and passes
  them through environment variables, never spliced into the code it evaluates:

  ```sh
  #!/bin/sh
  set -eu

  message="${1:?usage: remove-room-message <message id> <reason>}"
  reason="${2:?usage: remove-room-message <message id> <reason>}"

  ASH_TEMPLATE_RELEASE_COMMAND=migrate ASH_TEMPLATE_REMOVE_MESSAGE="$message" ASH_TEMPLATE_REMOVE_REASON="$reason" exec "$(dirname "$0")/ash_template" eval 'AshTemplate.Release.remove_room_message(System.fetch_env!("ASH_TEMPLATE_REMOVE_MESSAGE"), System.fetch_env!("ASH_TEMPLATE_REMOVE_REASON"))'
  ```

- It prints what it changed, in words, and changes nothing when it has nothing to do.

## A record of what was done

- An operator change that matters writes one row in the same transaction as the
  change, naming who, what and why.
- The row holds ids and the reason, never a copy of the content it acted on.
- Rows are never updated or deleted: the resource has create and read actions only.
- Staff read them through a staff-only read action, not a policy bypass.

## How a staff page looks

- Use `Regent.Primitives` (`button`, `field`, `notice`, `empty_state`) and the
  regent_ui panels, never bare `<button>` and `<input>` with classes no stylesheet
  defines.
- Show dates formatted and choices in words, never raw timestamps or atoms, and say
  who made each decision on record.

## Development tools

LiveDashboard, mail previews and any other development tool answer only a visitor on
this machine, and never in production. The template's wallet lab is the model:
`AshTemplateWeb.Showcase` with the `:lab` part lets `/showcase/onchain` answer only when
the showcase setting is `local` (development) and the visitor and address are both
loopback; everywhere else it is the site's own 404. A tool that must not even be
compiled into production goes inside a `dev_routes` block the site turns on in
`config/dev.exs` only, behind the same gate.
