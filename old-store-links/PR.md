## What

When a seller changes their username, links to the old store, products and posts now redirect to the new address.

- The last 10 usernames are kept, if the account has a product or a post. Nobody else can take one. The seller can take it back or use it for a new brand account.
- The username setting says "Links to your old username redirect here."
- `Onetime::BackfillUsernameRedirects` adds names from before this change.

## Why

Today those links return 404, or open someone else's store if they took the name.

The backfill reads the change history, trimmed to about 10 weeks, and the store addresses Stripe still holds, since a rename didn't update them until #8351. It skips names in use, reserved names, closed accounts and anything that isn't a store address.

**Run it before any job that refreshes those Stripe addresses.** `SyncStripeBusinessProfileUrlJob` overwrites them on every rename.

```ruby
Onetime::BackfillUsernameRedirects.process                  # dry run, writes nothing
Onetime::BackfillUsernameRedirects.process(dry_run: false)
```

It won't bring back every old link. The number is unknown until the dry run.

## Before/After

`mybrand` becomes `mypersonal`, then the old links are opened.

[Before video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/before.mp4) · [After video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/after.mp4)

| | Before | After |
| --- | --- | --- |
| Product, desktop | ![before-product-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/before-product-desktop-light.png) | ![after-product-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/after-product-desktop-light.png) |
| Product, mobile | ![before-product-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/before-product-mobile-light.png) | ![after-product-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/after-product-mobile-light.png) |
| Settings, desktop | ![before-settings-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/before-settings-desktop-light.png) | ![after-settings-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/after-settings-desktop-light.png) |
| Settings, mobile | ![before-settings-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/before-settings-mobile-light.png) | ![after-settings-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/after-settings-mobile-light.png) |

<details><summary>Dark</summary>

| | Before | After |
| --- | --- | --- |
| Settings, desktop | ![before-settings-desktop-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/before-settings-desktop-dark.png) | ![after-settings-desktop-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/after-settings-desktop-dark.png) |
| Settings, mobile | ![before-settings-mobile-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/before-settings-mobile-dark.png) | ![after-settings-mobile-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/old-store-links/after-settings-mobile-dark.png) |

</details>

## QA

1. As a seller with a product and a post, change the username in Settings.
2. Open the old store, product and post links. Each lands on the same page at the new address.
3. Create a brand account with the old username. It works.
4. Run the backfill dry run. It lists names and writes nothing.

## Test Results

- `username_redirects_spec`, `backfill_username_redirects_spec`, `create_brand_account_service_spec`, `username_generator_service_spec`: 95 examples, 0 failures
- `user_spec`: new examples pass. 55 others fail in my setup, the same 55 as on clean main.
- rubocop, eslint, typecheck, `bin/check-migration-versions`: clean
- Reviewed the final diff. Fixed: the backfill took reserved names and names of closed accounts, and an existing brand account couldn't take its admin's old name.

Verification: verified @ 6f01edc6a6adf75541487ab0b3b3b3a10a90e808 (ran: the four specs above; saw: 95 examples, 0 failures, old store, product and post links end on the new address)

AI-Model: claude-opus-5-6
AI-Provider: Anthropic
AI-Prompt: Problem: when a seller changes their username, every old
 store, product and post link returns 404. The branch keeps the last 10
 names and redirects them. Still to do: Regression: a seller renames
 `mybrand` to `mypersonal`, then can't create a brand account called
 `mybrand` ("Username has already been taken"). Free the name first in
 User::CreateBrandAccountService, inside the transaction:
 `creator.username_redirects.find_by(username: @username)&.destroy!`.
 Add a spec. db/schema.rb conflicts with main, and migration number
 [redacted] is now taken. Make a new one. The backfill script reads
 only about 10 weeks of change history. Stripe also holds old store
 addresses: until #8351, a rename didn't update `business_profile.url`.
 Read those names too, as a dry run by default. Skip names in use,
 closed accounts and anything that isn't a store address. Test with
 Stripe faked at HTTP level. This must run before any job that
 refreshes those Stripe addresses, so say that in the PR. Keep a name
 only if the account has a product or a post. Same rule in the script.
 Remove the cors.rb line and its spec. Settings line: "Links to your
 old username redirect here." Never claim it brings back all old links.
 The number is unknown until Gumroad runs the dry run.
