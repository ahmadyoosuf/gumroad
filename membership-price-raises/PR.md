# Apply membership price changes to members they skipped

## What

A seller can apply a new price to existing members. Some members were skipped or got the wrong price. This fixes four cases:

- Fixed-length members were never charged again, but kept access. They now pay the new price for the payments they have left.
- Members with no card, such as a gifted membership, were never asked for one and never ended. The renewal now fails and ends the membership as usual.
- Members whose first-month code had run out got it again, for good. They now pay the full new price.
- The job was queued before the new prices were saved. It now waits for the save.

The email now shows what the member really pays today as the previous price.

## Why

- `update_current_plan!` refuses fixed-length memberships and members whose card can't be read. `RecurringChargeWorker` then returned without charging, every time.
- It now applies the plan without the card step and lets the normal charge succeed or fail. That also covers a short Stripe outage.
- With a card on file, it waits for the next daily run instead if the member is switching to another billing period or the card needs an Indian mandate.
- `ScheduleMembershipPriceUpdatesJob` priced everyone with the code from their first purchase. It now checks if the code still covers the first charge at the new price.
- A fixed-length member still can't change plans by hand.

## Before/After

$10 plan raised to $12. The member used an 80% first-month code and now pays $10.

| | Before | After |
| --- | --- | --- |
| Email | $2 to $2.40 | $10 to $12 |
| Every renewal | $2.40 | $12 |

[Before video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/before.mp4) · [After video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/after.mp4)

| | Before | After |
| --- | --- | --- |
| Email | ![before-desktop-light-email](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/before-desktop-light-email.png) | ![after-desktop-light-email](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/after-desktop-light-email.png) |
| Desktop | ![before-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/before-desktop-light.png) | ![after-desktop-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/after-desktop-light.png) |
| Mobile | ![before-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/before-mobile-light.png) | ![after-mobile-light](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/after-mobile-light.png) |

<details><summary>Dark</summary>

| | Before | After |
| --- | --- | --- |
| Email | ![before-desktop-dark-email](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/before-desktop-dark-email.png) | ![after-desktop-dark-email](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/after-desktop-dark-email.png) |
| Desktop | ![before-desktop-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/before-desktop-dark.png) | ![after-desktop-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/after-desktop-dark.png) |
| Mobile | ![before-mobile-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/before-mobile-dark.png) | ![after-mobile-dark](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/membership-price-raises/after-mobile-dark.png) |

</details>

## When this ships

- Fixed-length members who are stuck today are charged once, at the new price, on the next daily run. They are not billed for the months they missed. Their price email may be months old, so you may want to write to them first.
- Members with no card who are stuck today get a failed payment email and then lose access.
- Members already moved to a price that is too low stay on it.

I can't see how many members are stuck. This lists price changes that are past due and were never applied:

```ruby
SubscriptionPlanChange.applicable_for_product_price_change_as_of(2.days.ago.to_date)
  .where.not(notified_subscriber_at: nil)
  .joins(:subscription).where(subscriptions: { deactivated_at: nil }).count
```

## Not covered

- A saved card that can never be read, when the member is switching billing period or needs an Indian mandate. It is still retried daily without a charge, as today.
- A member with no card who switches to a longer period keeps access until that period ends.

## QA

1. Create a $10 monthly membership and an 80% code that lasts one month. Buy it with the code and let it renew once.
2. Raise the tier to $12 and apply it to existing members.
3. The email says $10 to $12, and the next renewal is $12.
4. Repeat with a membership that ends after a fixed number of months. It renews at $12 and still ends on time.

## Test Results

- Subscription, renewal, price change, product save and mailer specs: 1227 examples, 0 failures
- Without the change, 10 of the new examples fail.
- rubocop: clean
- Reviewed the final diff. The first version could charge the old price during a Stripe outage. That is fixed and has specs.

Verification: verified @ fad48ce11694566621c104f316ffd063556cc9bc (ran: price change, renewal, subscription, product save and mailer specs; saw: 1227 examples, 0 failures, $12 at renewal where main charges $2.40)

AI-Model: claude-opus-5-6
AI-Provider: Anthropic
AI-Prompt: Raising a membership price for existing members:
 fixed-length members stop being charged but keep access; gifts stay
 active unpaid; a member on a used first-month code goes from $10 to $2
 for good; the job is queued before the save commits.
 subscription.rb:1421, schedule_membership_price_updates_job.rb:51,
 variant_category_updater_service.rb:402-408. Don't ship the queueing
 fix before the others. Don't auto-apply a second raise after the old
 date.
AI-Prompt: (summarised) Do the fixes one by one, each scored 7.5 or
 more, and keep the PR writing simple.
