# Known Gotchas

Hard-won knowledge from implementing auth in umbrella apps. Review these before and during implementation.

## 1. Petal `<.input>` vs `<.field>`

`<.input>` renders NO labels or errors. Always use `<.field>` for form fields in all auth LiveViews. After running `phx.gen.auth`, you must find-and-replace every `<.input>` with `<.field>` in the generated LiveViews.

## 2. Dual-repo sandbox in tests

In web tests, use `{WEB_MODULE}.Repo` for fixtures — NOT `{DOMAIN_MODULE}.Repo`. Both repos share the same DB but have separate sandbox transactions. Using the wrong repo causes `DBConnection.OwnershipError`.

## 3. Dark mode artifacts

Tailwind v4 defaults to OS `prefers-color-scheme` for dark mode. Petal styles include `dark:` variants that cause visual glitches. The scaffold skill adds `@custom-variant dark (&:is(.dark *));` to `app.css` to force class-based dark mode — verify this is present.

## 4. `render_slot(@inner_block)` vs `@inner_content`

When a layout is called as a component (`<Layouts.auth>`), content comes via `inner_block` slot. Use `{render_slot(@inner_block)}`. The `@inner_content` assign is only available when the layout is used as a root layout via `put_layout`.

## 5. `embed_templates "layouts/*"`

Adding `auth.html.heex` to the layouts directory automatically makes `<Layouts.auth>` available via `embed_templates` — no explicit function definition needed. Just add the `slot :inner_block, required: true` attr declaration.

## 6. Flash in LiveView redirects

When testing `push_navigate` during mount, flash is in the redirect tuple, not on a subsequent HTTP request:

```elixir
{:error, {:live_redirect, %{to: path, flash: flash}}} = live(conn, path)
```

Assert on `flash` directly — do NOT do a separate `get(conn, path)`.

## 7. Flash auto-hide requires JS hook

Petal Components has no built-in auto-dismiss. Define an `AutoClearFlash` hook in `app.js` and attach via `phx-hook="AutoClearFlash"`. The hook must:
- Skip `client-error` and `server-error` IDs (connection status should persist)
- Merge into the existing hooks object (including colocated hooks) before passing to `LiveSocket`
- Fade out over 0.5s, then send `lv:clear-flash` to clean up LiveView state

## 8. `extract_user_token` doesn't work with `invite_user`

The standard `extract_user_token` helper expects `{:ok, %{body: body}}` (notifier result). But `invite_user` wraps the notifier in `Ecto.Multi` and returns `{:ok, user}`.

For invitation fixtures, capture the token via `Process.put/get` in the URL function:

```elixir
def invite_user_fixture(attrs \\ %{}, repo \\ Domain.Repo) do
  # ... build attrs, create organization if needed ...
  {:ok, user} =
    Identity.invite_user(attrs, fn token ->
      Process.put(:invitation_token, token)
      "http://localhost/users/invitation/#{token}"
    end, repo)

  token = Process.delete(:invitation_token)
  {user, token}
end
```

This works because `Ecto.Multi.run` executes in the same process.

## 9. `hashed_password` and `name` must be nullable

Invited users have no name or password until they accept. The `users` table must allow NULL for both `hashed_password` and `name`. The standard `phx.gen.auth` migration makes `hashed_password` NOT NULL — you must change this.

## 10. Moving generated files to domain app

When `phx.gen.auth` runs in the web app, it generates schemas and context in `apps/web_app/lib/web_app/`. You must:
- Move `User`, `UserToken`, `UserNotifier` schemas to `apps/domain/lib/domain/identity/`
- Move the `Identity` context to `apps/domain/lib/domain/identity.ex`
- Update all module names from `{WEB_MODULE}.Identity.*` to `{DOMAIN_MODULE}.Identity.*`
- Delete the originals from the web app
- Update all web-side references to point to `{DOMAIN_MODULE}.Identity`

## 11. `repo` parameter threading

The generated context hardcodes `Repo` calls. For umbrella flexibility, refactor all context functions to accept `repo` as a parameter (typically the last param). This allows web tests to pass `{WEB_MODULE}.Repo` while domain tests use `{DOMAIN_MODULE}.Repo`.
