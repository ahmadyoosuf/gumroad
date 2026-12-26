# Ask sellers with no payout method to add one

## What

- Sellers who lost their payout method now get the monthly "Please add a payment account to Gumroad" email.
- The Payouts page asks them to add a method instead of showing a payout date.

## Why

- Changing country or a refused PayPal address saves the payout address as `""`. The reminder job only looked for `NULL`, so these sellers never heard from it.
- The page showed a date and an empty "Will be sent to:", but the payout run skips sellers with no method.
- The page asks only when the seller has no payout method on file, the same rule as the email.

## Before/After

A seller with a $240 balance and no payout method.

[Before video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/before.mp4) · [After video](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/after.mp4)

| | Before | After |
| --- | --- | --- |
| Desktop | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/before-desktop-light.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/after-desktop-light.png) |
| Mobile | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/before-mobile-light.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/after-mobile-light.png) |

<details><summary>Dark</summary>

| | Before | After |
| --- | --- | --- |
| Desktop | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/before-desktop-dark.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/after-desktop-dark.png) |
| Mobile | ![before](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/before-mobile-dark.png) | ![after](https://raw.githubusercontent.com/ahmadyoosuf/gumroad/pr-media/payout-setup-reminder/after-mobile-dark.png) |

</details>

## When this ships

The first run emails everyone missed so far. I can't see how many that is. This counts them:

```ruby
User.payment_reminder_risk_state.announcement_notification_enabled
  .where(payment_address: "").holding_balance_more_than(1000).to_a.count do |user|
    user.active_bank_account.nil? && user.stripe_connect_account.blank? &&
      !user.has_paypal_account_connected? && user.form_email.present?
  end
```

## Not covered

- With a chargeback reserve, the page still doesn't ask for a method. The email does go out.
- If a connected Stripe account isn't used for payouts, or PayPal doesn't return the address, the page looks the same as today.
- The below-minimum notice and the upcoming payouts in the API are unchanged.

## QA

1. Take a seller with a balance over the payout minimum, no bank or connected account, and `payment_address: ""`.
2. Open Payouts. It says "Next payout: needs a payout method" with a link to payment settings.
3. Run `SendPaymentReminderWorker.new.perform`. The seller gets the email.

## Test Results

- Payout, payment settings, country change, user and mailer specs: 2,240 examples, 1 failure. It is `settings_presenter_spec.rb:300`, which looks up example.com and fails the same way on main in my environment.
- Payouts page tests: 28 passed
- Without the change, 6 of the 7 new tests fail. The other one guards the "no method" case.
- rubocop, eslint, typecheck: clean
- Reviewed the final diff. The first version could ask a seller with a connected account to add a method. That is fixed and has tests.

Verification: verified @ 211b76835f22c3cf536007f84a18a4f2dd214d07 (ran: payout, payment settings, country change, user and mailer specs, the reminder job and the Payouts page locally; saw: 2,240 examples with 1 failure that main also has, the cleared seller emailed, and the page asking for a payout method)

AI-Model: claude-opus-5-6
AI-Provider: Anthropic
AI-Prompt: (summarised) Sellers with no payout method miss the reminder
 email and still see a payout date. Verify both, then fix them.
