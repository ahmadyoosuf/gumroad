# Charge the remaining installments of a call

## What

A call sold in installments only collected the first payment. The rest now go through.

- Only the first payment of a call needs a booking.
- A call keeps its time slot after the buyer pays the plan off.
- A failed plan can't restart if someone else has booked its slot.

## Why

- Every purchase of a call had to have its own booking. Later installments don't have one, so each renewal crashed with "Call can't be blank" before it reached the card. After a few days the plan was marked as failed.
- Paying off a plan ends its subscription, and an ended subscription gave up the slot. No plan got that far before, so this comes with the first change.
- A failed plan gives up its slot. A restart now checks the slot under the same lock as checkout. If the call has already happened, the buyer can still restart and finish paying.

## Before/After

A $300 call in 3 payments, on the seller's page for that sale.

| | Before | After |
| --- | --- | --- |
| Collected | $100 | $300 |
| Page shows | 2 charges remaining | 0 charge remaining |

[Before video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/before.mp4) · [After video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/after.mp4)

| | Before | After |
| --- | --- | --- |
| Desktop | ![before-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/before-desktop-light.png) | ![after-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/after-desktop-light.png) |
| Mobile | ![before-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/before-mobile-light.png) | ![after-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/after-mobile-light.png) |

<details><summary>Dark</summary>

| | Before | After |
| --- | --- | --- |
| Desktop | ![before-desktop-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/before-desktop-dark.png) | ![after-desktop-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/after-desktop-dark.png) |
| Mobile | ![before-mobile-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/before-mobile-dark.png) | ![after-mobile-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/installment-calls/after-mobile-dark.png) |

</details>

## When this ships

- Plans that are late but not failed yet are charged one payment on the next run, then once per period.
- Plans that already failed stay failed. The buyer can restart them.

I can't see how many sales this hit. This counts call plans that failed after one payment:

```ruby
Subscription.is_installment_plan.where.not(failed_at: nil).joins(:link)
  .where(links: { native_type: Link::NATIVE_TYPE_CALL }).count { |s| s.purchases.successful.count == 1 }
```

## Not covered

- Restarting a failed plan ignores the daily call limit. It only checks the time slot.

## QA

1. Create a $300 call with 3 installments and book it.
2. Move the clock to the next payment date and run `RecurringChargeWorker` for the subscription. Repeat once.
3. The sale page shows three $100 charges and none remaining.
4. The time slot is still taken on the product page.

## Test Results

- Call, purchase, installment plan, renewal, subscription and receipt specs: 2524 examples, 0 failures
- Without the change, 5 of the 9 new examples fail.
- rubocop: clean
- Reviewed the final diff. The first version let a restarted plan double-book a resold slot. That is fixed and has a spec.

Verification: verified @ 2b3dfb3ebba8af1c74b9f11fd3bcc42b577499fb (ran: call, purchase, installment plan, renewal, subscription and receipt specs; saw: 2524 examples, 0 failures, 3 payments of $100 where main collects 1)

AI-Model: claude-opus-5-6
AI-Provider: Anthropic
AI-Prompt: (summarised) A call sold on an installment plan is charged
 only once, purchase.rb:408. Verify it first.
AI-Prompt: (summarised) Do the fixes one by one, each scored 7.5 or
 more, and keep the PR writing simple.
