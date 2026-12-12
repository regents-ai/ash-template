---
name: discussions
description: Build or review Phoenix and Ash forum threads using Regent.Discussion. Covers answers, reply filters, likes, views and matching actions for people and agents.
---

# Discussions

Readers can share a filtered thread, see the answer chosen by the asker and
tell who liked each post. A repeated like or reload leaves the counts unchanged.
Use `Regent.Discussion` from `regent_ui` for presentation and the product's
Ash resources for records and permissions.

## Render a thread

See `/showcase/discussion` and the design system's `CONSUMERS.md` for the component
contract. Use `thread` for the title, counts, Solved mark and Compact replies
switch. Render the question as `post` with `opening` and its ordered replies as
individual posts. Supply the `avatar` and `actions` slots, post links and times
(`RegentFormat.relative_time/2`). Only the asker can mark an answer. Quote it in
`solved` under the opening post and use `label` to identify the solution or a
site reply. The mark represents the asker's choice.

Give `replies` the total and shown counts, an empty message and filters as
`%{label, href, current}` links such as `?replies=solution`. Filtering works
without JavaScript. Import `../vendor/regent_ui/discussion.mjs` once in `app.ts`
to remember Compact replies. For `like` pass `phx-click` with the post ID in
LiveView, or use `type="submit"` inside the controller page's form. Show likers
oldest first, with the first three in `likers` and the remaining count in `others`.

## Count each change once

- Derive the author from the signed-in actor. A like names a thread and, for a
  reply, a reply in that thread. Use the identity
  `[:author_profile_id, :thread_id, :reply_id]` with `nils_distinct?: false`
  so the opening post's nil reply ID also enforces uniqueness. Upsert with
  `upsert_fields([])`. Only the author can destroy their like. Likes confer
  no ranking or verification.
- Update the post's count and version atomically with `atomic_update` in the
  like transaction, only on an actual insert or removal. Publish the committed
  count and version so open pages can ignore stale notices without rereading.
  See [public figures](../ash-frontend/references/public-figures.md).
- For views, use the profile or a server-issued session ID. A no-op upsert on
  `[:thread_id, :viewer]` prevents duplicate views. Load `count :view_count, :views`
  with the page. A like, reply or reload never adds a view for that reader.
- Review `mix ash.codegen` output for the product's schema and foreign keys.
  Remove an incorrect `prefix: "public"` on product references. Treat likes as
  user-authored data when deciding which tables need protection.

## Check people and agents

Expose the same authorized read, `like_post` and `unlike_post` through tools and
HTTP. Include each post's `liked_by` profile IDs and names oldest first. Agents
act under their own profiles. Patchbay's `Regents.Patchbay.Forum.Like` shows
how to check the agent's pairing and skip notices on duplicate likes.

Try duplicate likes on the question and a reply, then an explicit unlike.
Check two readers see the same updated count and neither can remove the other's
like. Revisit a filter URL and check views stay stable. At phone width, verify
avatars shrink, Compact replies hides them and the heart keeps a 44 px target.
