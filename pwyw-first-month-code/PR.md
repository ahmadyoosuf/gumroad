# Renew pay-what-you-want memberships at the price the buyer picked

## What

A pay-what-you-want membership bought with a first-month code dropped to the tier's minimum once the code ended. It now renews at the price the buyer picked.

- New sales store the picked price and renew at it.
- Checkout says what comes after the first payment.
- The member can replace a card without "The price just changed!".
- Restarting at checkout with a code works the same way.

## Why

- The sale only stored the tier's minimum as the price before the discount, so that is what the renewal used.
- The picked price goes into `pre_discount_displayed_price_cents`, which once-per-cart codes already use. No migration.
- It is only stored if the picked price minus the code matches what the buyer paid, so a changed request can't set it.
- The manage page compared the new price with the discounted first payment. It now compares it with the renewal price.

## Before/After

A $5 minimum, a buyer who picks $50, and a 50% code for the first month.

| | Before | After |
| --- | --- | --- |
| First month | $25 | $25 |
| Next months | $5 | $50 |

[Before video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before.mp4) · [After video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after.mp4)

| | Before | After |
| --- | --- | --- |
| Checkout, desktop | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before-checkout-desktop-light.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after-checkout-desktop-light.png) |
| Checkout, mobile | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before-checkout-mobile-light.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after-checkout-mobile-light.png) |
| Charges, desktop | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before-charges-desktop-light.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after-charges-desktop-light.png) |
| Charges, mobile | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before-charges-mobile-light.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after-charges-mobile-light.png) |

<details><summary>Dark</summary>

| | Before | After |
| --- | --- | --- |
| Checkout, desktop | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before-checkout-desktop-dark.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after-checkout-desktop-dark.png) |
| Checkout, mobile | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before-checkout-mobile-dark.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after-checkout-mobile-dark.png) |
| Charges, desktop | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before-charges-desktop-dark.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after-charges-desktop-dark.png) |
| Charges, mobile | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/before-charges-mobile-dark.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/pwyw-first-month-code/after-charges-mobile-dark.png) |

</details>

## When this ships

- Existing members keep the price they renew at today. Their picked price was never stored in that column.
- If the code makes the first payment free, nothing changes, since no card was saved.
- For Indian cards, the bank approval is now asked for the full renewal price, not the discounted first payment.

I can't see how many members this hit. This counts pay-what-you-want sales with a limited code:

```ruby
Purchase.successful.is_original_subscription_purchase
  .joins(:purchase_offer_code_discount, :variant_attributes)
  .where.not(purchase_offer_code_discounts: { duration_in_months: nil })
  .where(base_variants: { customizable_price: true }).distinct.count
```

## Not covered

- Changing the price or seats during a free trial still loses the picked price, as it does today.
- A lapsed member who restarts with the same code and pays exactly their old full price renews at that price, not the new one they picked.

## QA

1. Create a membership with a pay-what-you-want tier, a $5 minimum, and a 50% code for the first month.
2. Open checkout with the code and $50. It shows US$25 and "US$50 monthly after".
3. Buy it, move the clock past the first month and run `RecurringChargeWorker` for the subscription.
4. The sale page shows $25, then $50.

## Test Results

- Subscription, purchase, order, renewal, buyer currency, offer code, checkout presenter and receipt specs: 3591 examples, 0 failures
- Checkout component tests: 813 passed
- Without the change, 8 of the 12 new specs and both new checkout tests fail. The other 4 guard what must stay the same.
- rubocop, eslint, typecheck: clean
- Reviewed the final diff. The first version missed restarts at checkout and showed a cent less for a listed EUR price. Both are fixed and have tests.

Verification: verified @ ec9d56e2b609f021312943000df14a877f9a53f0 (ran: subscription, purchase, order, renewal, buyer currency, offer code, checkout presenter and receipt specs; saw: 3591 examples, 0 failures, and 8 of the 12 new specs fail on main)

AI-Model: claude-opus-5-6
AI-Provider: Anthropic
AI-Prompt: (summarised) A pay-what-you-want member who used a
 first-month code drops to the minimum price. Verify it, then fix it for
 new sales only.
