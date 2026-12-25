## What

Checkout shows €23.80 for a membership listed in the buyer's currency, but Gumroad charges it in dollars. This charges it in euros, at signup and on renewal.

- `POST /orders` keeps `payment_element_mount_currency` and `payment_method_list_token`.
- Renewals and restarts at checkout charge the listed currency. VAT uses the day's rate, so a renewal can differ by a cent.
- A membership plus a one-time product shows and charges dollars. The card form used to be in euros.
- Won and Taiwan dollar memberships stay in dollars. Gumroad and Stripe count those in different units.

Two changes for existing members:

- If a listed price is stored and renewals fell back to dollars, the next one is in the listed currency.
- Charges from the manage page are now always in dollars, as that page shows. UPI and rupee mandate cards keep rupees.

## Why

Since #9391 the page sends both fields, but `OrdersController#create` dropped them. Allowing just those two fixes signup and still renews in dollars.

## Before/After

€20 membership, German buyer, 19% VAT.

| | Before | After |
| --- | --- | --- |
| Page | €23.80 | €23.80 |
| Signup charge request | 2768 usd | 2380 eur |
| Renewal charge request | 2768 usd | 2380 eur |

[Before video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/before.mp4) · [After video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/after.mp4)

| | Before | After |
| --- | --- | --- |
| Checkout | ![before-desktop-light-checkout](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/before-desktop-light-checkout.png) | ![after-desktop-light-checkout](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/after-desktop-light-checkout.png) |
| Desktop | ![before-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/before-desktop-light.png) | ![after-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/after-desktop-light.png) |
| Mobile | ![before-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/before-mobile-light.png) | ![after-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/after-mobile-light.png) |

<details><summary>Dark</summary>

| | Before | After |
| --- | --- | --- |
| Checkout | ![before-desktop-dark-checkout](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/before-desktop-dark-checkout.png) | ![after-desktop-dark-checkout](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/after-desktop-dark-checkout.png) |
| Desktop | ![before-desktop-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/before-desktop-dark.png) | ![after-desktop-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/after-desktop-dark.png) |
| Mobile | ![before-mobile-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/before-mobile-dark.png) | ![after-mobile-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/listed-currency-memberships/after-mobile-dark.png) |

</details>

## Not covered

UK buyers of dollar or euro listed memberships, from sellers on Gumroad-managed Stripe accounts, still pay pounds first and dollars on renewal, same as today.

## QA

1. For a seller, turn on `buyer_currency_charging`, `buyer_local_currency`, `buyer_currency_subscriptions`, `checkout_listed_currency_direct_charge` and `stripe_payment_element_checkout`.
2. List a €20 monthly membership and buy it from Germany. The page and the charge are €23.80.
3. After the period ends, run `RecurringChargeWorker` for the subscription. The renewal is in euros.
4. Add a one-time euro product to the cart. The button and the charge are in dollars.

## Test Results

- Orders, checkout, subscription, renewal and Indian mandate specs: 2657 examples, 0 failures
- The five new `orders_controller_spec.rb` examples fail on main. One fails if the page sends a field the server drops.
- rubocop, eslint, typecheck: clean
- Reviewed the final diff. No code bug found, and one spec made stricter.

Verification: verified @ 0d76212f17b3d50fdef2c71858460048143529aa (ran: orders, checkout, subscription and renewal specs; saw: 2657 examples, 0 failures, 2380 eur at signup and at renewal)

AI-Model: claude-opus-5-6
AI-Provider: Anthropic
AI-Prompt: Problem: since #9391, checkout shows EUR 23.80 for a
 membership listed in the buyer's currency, but the card is charged in
 dollars, because OrdersController#create drops
 `payment_element_mount_currency` and `payment_method_list_token`.
 Allowing only those two would send renewals back to dollars, so the
 branch fixes renewals too. Still to do: Mixed cart: a membership plus
 a one-time product, both in euros, showed euros and charged dollars in
 an earlier version. Check `direct_listed_membership_shape?` (`any?` to
 `all?` fixed it then). Page and charge must match. Add a spec. Add one
 spec that posts to POST /orders and follows the membership through a
 renewal, same total with VAT. Add one that fails if the page sends a
 field the server drops. Check that won and Taiwan dollars aren't
 charged 100 times too much. Prove the new specs fail on main and pass
 here. Say plainly in the PR what isn't covered: UK buyers of dollar or
 euro listed memberships from sellers on Gumroad-managed Stripe
 accounts still pay pounds first and dollars on renewal, same as today.
 Don't write "overcharged": the value is about the same.
