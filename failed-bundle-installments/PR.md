# Close a bundle's products when its installments stop

## What

When a buyer stops paying for a bundle sold in installments, the bundle closed but the products inside stayed open. They now close with it, and reopen if the buyer restarts the plan.

- Covers the download page, reading and streaming, Send to Kindle, library downloads, the mobile app and Discord.
- The closed page has an "Update payment method" button.
- Nothing changes for buyers who paid in full, bought the bundle outright or bought a product separately.

## Why

- Each check looked at the purchase's own subscription. A product inside a bundle has none, so it always passed.
- The checks now ask one method on `Purchase`, which follows the bundle's plan.
- The help center already says buyers lose access after failed payments, and single products work that way.

## Before/After

A $300 bundle of two courses in 3 payments. The buyer paid once, then the plan failed.

[Before video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/before.mp4) · [After video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/after.mp4)

| | Before | After |
| --- | --- | --- |
| Desktop | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/before-desktop-light.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/after-desktop-light.png) |
| Mobile | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/before-mobile-light.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/after-mobile-light.png) |

<details><summary>Dark</summary>

| | Before | After |
| --- | --- | --- |
| Desktop | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/before-desktop-dark.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/after-desktop-dark.png) |
| Mobile | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/before-mobile-dark.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/failed-bundle-installments/after-mobile-dark.png) |

</details>

## When this ships

Buyers whose bundle plan already failed or was cancelled lose access right away. They can restart a failed plan from the closed page. I can't see how many there are. This counts them:

```ruby
Subscription.is_installment_plan.joins(:link).merge(Link.is_bundle)
  .where("failed_at IS NOT NULL OR cancelled_at IS NOT NULL")
  .reject(&:charges_completed?).count
```

## Not covered

- Buyers on a failed bundle plan still get the seller's posts for the products inside.
- Each later payment adds the products inside to the library again. That is a separate bug, and those copies close too.

## QA

1. Create a bundle with an installment plan and buy it with the first payment.
2. Open a product inside it from the library. It opens.
3. Run `unsubscribe_and_fail!` on the subscription and reload. The page says the plan is inactive.
4. Click "Update payment method" and restart the plan. The product opens again.

## Test Results

- URL redirect, purchase, subscription, bundle, library, mobile API, Discord, integration and renewal specs: 2,985 examples, 0 failures
- Without the change, 9 of the 14 new specs fail. The other 5 guard access that must stay open.
- rubocop: clean
- Reviewed the final diff. The first version left files in the mobile API and kept buyers in Discord. Both are fixed and have tests.

Verification: verified @ 9d14e0e756711abf73c565d918586df5f5b54bbd (ran: URL redirect, purchase, subscription, bundle, library, mobile API, Discord, integration and renewal specs; saw: 2,985 examples, 0 failures, and the product page closed in a local browser after the plan failed)

AI-Model: claude-opus-5-6
AI-Provider: Anthropic
AI-Prompt: (summarised) Products inside a bundle stay open after its
 installment payments stop. Verify it, then fix it so they follow the
 bundle's plan.
