# frozen_string_literal: true

# Replays membership renewals day by day through Gumroad's own code and prints what each buyer went through.
#
#   bundle exec ruby renewal_replay.rb        from the root of a checkout that can run its specs
#
# Run it on main, then on the branch. It uses the test database, a real Redis and a real Sidekiq
# processor, with the job lock switched on as it is outside tests. The clock is fake, and so are
# Stripe and PayPal, which answer from FakeStripe and FakePaypal below. Nothing leaves the machine.
# LOCK=until_executing changes only the lock, to show what that one word would do by itself. It empties
# the two Redis databases it is given and deactivates the subscriptions in the test database.

ENV["RAILS_ENV"] = "test"
ENV["DISABLE_TEST_REDIS_ISOLATION"] = "1"
STDERR.reopen(File::NULL) unless ENV["DEBUG"]
require "sidekiq/cli" # Sidekiq.server? is true, so config/initializers/sidekiq.rb installs the server middleware
require File.expand_path("config/environment", Dir.pwd)
require "factory_bot_rails"
require "webmock"
include ActiveSupport::Testing::TimeHelpers, FactoryBot::Syntax::Methods

SidekiqUniqueJobs.config.enabled = true
Sidekiq::Testing.disable! if defined?(Sidekiq::Testing)
Sidekiq.default_configuration.logger.level = Logger::FATAL
Rails.logger.level = :fatal
ActiveJob::Base.queue_adapter = :test
FactoryBot.definition_file_paths = [Rails.root.join("spec/support/factories").to_s]
FactoryBot.reload
RecurringChargeWorker.sidekiq_options(lock: ENV["LOCK"].to_sym) if ENV["LOCK"]

# Takes the money or says no, one answer per charge attempt. The last answer repeats.
class FakeStripe
  attr_accessor :answers, :before_reply, :sellers_own_account, :failed_reads
  attr_reader :attempts, :taken

  def initialize
    @attempts, @taken, @seen, @failed_reads = [], [], {}, 0
  end

  def call(request)
    path, params = request.uri.path, Rack::Utils.parse_nested_query(request.body.to_s)
    case [request.method, path]
    in [:post, "/v1/payment_intents"]
      # A resent request with the same key is the same charge, as at Stripe.
      reply = @seen[request.headers["Idempotency-Key"]] ||= answer(params)
      before_reply&.call
      reply
    in [:get, "/v1/charges"]
      group = Rack::Utils.parse_nested_query(request.uri.query)["transfer_group"]
      ok(object: "list", has_more: false, url: "/v1/charges", data: taken.select { _1[:transfer_group] == group })
    in [:get, %r{\A/v1/charges/}]
      if sellers_own_account && request.headers["Stripe-Account"].nil?
        error(404, type: "invalid_request_error", code: "resource_missing", message: "No such charge")
      elsif (self.failed_reads -= 1) >= 0
        { status: 500, headers: { "Content-Type" => "application/json", "Stripe-Should-Retry" => "false" }, body: { error: { type: "api_error", message: "lost" } }.to_json }
      else
        ok(taken.find { _1[:id] == File.basename(path) })
      end
    in [_, %r{\A/v1/customers}]
      ok(id: "cus_x", object: "customer")
    in [_, %r{\A/v1/payment_methods}]
      ok(id: "pm_x", object: "payment_method", type: "card", customer: "cus_x", billing_details: { address: { postal_code: "94105" } },
         card: { brand: "visa", last4: "4242", exp_month: 12, exp_year: 2040, country: "US", fingerprint: "fp_x", checks: { cvc_check: "pass", address_postal_code_check: "pass" } })
    else
      raise "FakeStripe has no answer for #{request.method} #{path}"
    end
  end

  private
    def answer(params)
      attempts << Time.current
      case answers.size > 1 ? answers.shift : answers.first
      when :declined then error(402, type: "card_error", code: "card_declined", decline_code: "insufficient_funds", message: "Your card has insufficient funds.")
      when :refused then error(400, type: "invalid_request_error", code: "resource_missing", message: "No such payment method.")
      when :paid then paid(take(params))
      when :paid_but_answer_lost
        take(params)
        { status: 500, headers: { "Content-Type" => "application/json", "Stripe-Should-Retry" => "false" }, body: { error: { type: "api_error", message: "lost" } }.to_json }
      end
    end

    def take(params)
      id = "ch_#{SecureRandom.hex(8)}"
      amount = params["amount"].to_i
      taken << {
        id:, object: "charge", amount:, amount_refunded: 0, currency: "usd", status: "succeeded", refunded: false, captured: true, dispute: nil, application_fee: nil, destination: nil, transfer: nil, metadata: {}, at: Time.current,
        created: Time.current.to_i, transfer_group: params["transfer_group"], payment_method: "pm_x", outcome: { risk_level: "normal" }, billing_details: { address: { postal_code: "94105" } },
        payment_method_details: { type: "card", card: { brand: "visa", last4: "4242", exp_month: 12, exp_year: 2040, country: "US", fingerprint: "fp_x", checks: { cvc_check: "pass", address_postal_code_check: "pass" } } },
        balance_transaction: { id: "txn_#{id}", object: "balance_transaction", amount:, net: amount - 59, currency: "usd", fee: 59, fee_details: [{ type: "stripe_fee", amount: 59, currency: "usd" }] },
      }
      taken.last
    end

    def paid(charge) = ok(id: "pi_#{charge[:id]}", object: "payment_intent", status: "succeeded", latest_charge: charge[:id], amount: charge[:amount], currency: "usd")
    def ok(body) = { status: 200, headers: { "Content-Type" => "application/json" }, body: body.to_json }
    def error(status, **body) = { status:, headers: { "Content-Type" => "application/json" }, body: { error: body }.to_json }
end

# Takes the money for every order. The first capture answers with an error all the same.
module FakePaypal
  ORDERS = {}

  def create_order(purchase_unit_info:) = reply(201, id: "ORDER#{ORDERS.size + 1}".tap { ORDERS[_1] = nil }, status: "CREATED")

  def capture(order_id:, billing_agreement_id: nil)
    $stripe.attempts << Time.current
    $stripe.taken << { at: Time.current }
    ORDERS[order_id] = { id: "CAP-#{order_id}", status: "COMPLETED", amount: { currency_code: "USD", value: "10.00" }, seller_receivable_breakdown: { paypal_fee: { currency_code: "USD", value: "0.59" } } }
    $stripe.attempts.size == 1 ? reply(500, name: "INTERNAL_SERVER_ERROR", details: nil) : fetch_order(order_id:)
  end

  def fetch_order(order_id:)
    reply(200, id: order_id, status: "COMPLETED", purchase_units: [{ payee: { merchant_id: "x" }, amount: { currency_code: "USD", value: "10.00" }, payments: { captures: [ORDERS[order_id]].compact } }])
  end

  private
    def reply(status_code, body) = OpenStruct.new(status_code:, result: JSON.parse(body.to_json, object_class: OpenStruct))
end
PaypalRestApi.prepend(FakePaypal)

WebMock.enable!
WebMock.disable_net_connect!(allow_localhost: true)
WebMock.stub_request(:get, /pwnedpasswords/).to_return(body: "")
WebMock.stub_request(:any, %r{\Ahttps://api\.stripe\.com/}).to_return { |request| $stripe.call(request) }

SIDEKIQ = Sidekiq.default_configuration
CAPSULE = SIDEKIQ.default_capsule.tap { _1.queues = %w[critical default low]; _1.concurrency = 1 }
PROCESSOR = Sidekiq::Processor.new(CAPSULE)
SCHEDULER = Sidekiq::Scheduled::Enq.new(SIDEKIQ)
RENEWAL_JOBS = %w[RecurringChargeWorker UnsubscribeAndFailWorker ChargeDeclinedReminderWorker FindSubscriptionsWithMissingChargeWorker].freeze

def run_due_jobs
  loop do
    SCHEDULER.enqueue_jobs
    Sidekiq::Queue.all.each { |queue| queue.each { |job| job.delete if RENEWAL_JOBS.exclude?(job.klass) } }
    break if Sidekiq::Queue.all.sum(&:size).zero?
    PROCESSOR.send(:process_one)
  end
end

def booked(subscription) = Sidekiq::ScheduledSet.new.select { _1.klass == "RecurringChargeWorker" && _1.args[0] == subscription.id }

START = Time.utc(2027, 1, 1, 12)

def new_member(answers, first_run: :booked, setup: nil)
  $stripe = FakeStripe.new
  $stripe.answers = answers
  Sidekiq.redis(&:flushdb)
  $redis.flushdb
  Subscription.update_all(deactivated_at: START)
  travel_to(START) do
    MerchantAccount.gumroad("stripe") || create(:merchant_account, user: nil, charge_processor_id: "stripe", charge_processor_merchant_id: nil)
    seller = create(:user, username: "s#{SecureRandom.hex(6)}")
    product = create(:membership_product_with_preset_tiered_pricing, user: seller)
    original = create(:membership_purchase, link: product, seller:, price_cents: 10_00, displayed_price_cents: 10_00, total_transaction_cents: 10_00, succeeded_at: START, created_at: START)
    card = CreditCard.new(visual: "**** **** **** 4242", card_type: "visa", expiry_month: 12, expiry_year: 2040, stripe_customer_id: "cus_x", processor_payment_method_id: "pm_x",
                          stripe_card_id: "pm_x", stripe_fingerprint: "fp_x", charge_processor_id: "stripe", card_country: "US").tap { _1.save!(validate: false) }
    original.update_columns(credit_card_id: card.id)
    original.subscription.tap do |sub|
      sub.update_columns(credit_card_id: card.id)
      Sidekiq.redis(&:flushdb)
      ActiveJob::Base.queue_adapter.enqueued_jobs.clear
      setup&.call(sub.reload, product.user)
      sub.reload.schedule_charge(START + sub.period) if first_run == :booked
    end
  end
end

# The seller takes payments on a Stripe account of their own, and Gumroad's first look at a finished charge fails.
OWN_STRIPE_ACCOUNT = lambda do |_, seller|
  create(:merchant_account_stripe_connect, user: seller)
  Feature.activate_user(:merchant_migration, seller)
  seller.update!(check_merchant_account_is_linked: true)
  $stripe.sellers_own_account, $stripe.failed_reads = true, 1
end

PAYPAL_BUYER = lambda do |subscription, seller|
  create(:merchant_account_paypal, user: seller, charge_processor_merchant_id: "PP#{SecureRandom.hex(5)}", currency: "usd", country: "US")
  card = CreditCard.new(visual: "buyer@example.com", card_type: "paypal", charge_processor_id: "paypal", paypal_billing_agreement_id: "B-1", card_country: "US").tap { _1.save!(validate: false) }
  [subscription, subscription.original_purchase].each { _1.update_columns(credit_card_id: card.id) }
end

def replay(title, answers, days: 6, periods: 1, first_run: :booked, setup: nil)
  subscription = new_member(answers, first_run:, setup:)
  due = START + subscription.period
  day = ->(time) { ((time - due) / 1.day).round(2) }
  stop = START + periods * subscription.period + days.days
  now = due - 6.hours
  sweep = now
  while now <= stop
    travel_to(now) do
      # The safety net: every 6 hours it looks for memberships that missed a charge.
      if now >= sweep
        FindSubscriptionsWithMissingChargeWorker.perform_async(subscription.id % 10)
        sweep += 6.hours
      end
      run_due_jobs
      yield subscription, now if block_given?
      run_due_jobs
    end
    now = [sweep, *Sidekiq::ScheduledSet.new.map { _1.at + 1 }.select { _1 > now }].min
  end

  mails = ActiveJob::Base.queue_adapter.enqueued_jobs.filter_map { _1[:args][1] if _1[:args][0].to_s.match?(/Customer/) }
  subscription.reload
  puts "", title
  tries = $stripe.attempts.map { day.(_1) }
  puts "  tries:    #{tries.size}#{tries.size > 12 ? ", from day #{tries.first} to day #{tries.last}" : ", on day #{tries.join(', ')}"}"
  puts "  charged:  #{$stripe.taken.size} time#{'s' unless $stripe.taken.size == 1}#{", on day #{$stripe.taken.map { |charge| day.(charge[:at]) }.join(', ')}" if $stripe.taken.any?}"
  puts "  emails:   #{mails.count('subscription_card_declined')} card declined, #{mails.count('subscription_card_declined_warning')} reminder, #{mails.count('subscription_autocancelled')} canceled"
  puts "  member:   #{subscription.alive? ? 'kept' : "lost on day #{day.(subscription.failed_at)}"}"
  travel_to(stop) { puts "  next charge booked for day #{booked(subscription).map { day.(_1.at) }.join(', ').presence || 'none'}" } if subscription.alive?
end

def at_the_same_moment(*jobs)
  $stripe.before_reply = -> { sleep 1.5 }
  jobs.each_with_index.map do |job, index|
    Thread.new do
      sleep index * 0.5
      ActiveRecord::Base.connection_pool.with_connection { job.call }
    end
  end.each(&:join)
end

def report_charges(title, subscription, *notes)
  subscription.reload
  recorded = subscription.purchases.not_is_original_subscription_purchase.map(&:purchase_state).tally.map { |state, count| "#{count} #{state}" }.join(", ")
  puts "", title, "  charged:  #{$stripe.taken.size} time#{'s' unless $stripe.taken.size == 1}", "  recorded: #{recorded}", *notes.map { "  #{_1}" }
end

def run_together(title, *jobs)
  subscription = new_member(%i[paid])
  travel_to(START + subscription.period) { at_the_same_moment(*jobs.map { |args| -> { RecurringChargeWorker.new.perform(subscription.id, *args) } }) }
  report_charges(title, subscription)
end

# kill -9 right after Stripe took the money and before Gumroad saved anything about it.
def kill_midway(title)
  subscription = new_member(%i[paid])
  due = START + subscription.period
  ledger = File.join(Dir.mktmpdir, "taken")
  travel_to(due) do
    Process.wait(fork do
      $stripe.before_reply = -> { File.binwrite(ledger, Marshal.dump($stripe.taken)); Process.kill(:KILL, Process.pid) }
      RecurringChargeWorker.new.perform(subscription.id)
    end)
  end
  $stripe.taken.replace(Marshal.load(File.binread(ledger)))
  notes = [[1.minute, "Sidekiq runs the job again"], [5.hours, "the 6-hourly check on stuck purchases"]].map do |wait, what|
    travel_to(due + wait) { wait == 1.minute ? RecurringChargeWorker.new.perform(subscription.id) : SyncStuckPurchasesJob.new.perform }
    "after #{wait.inspect}, #{what}: charged #{$stripe.taken.size} time, last purchase #{subscription.purchases.reload.last.purchase_state}"
  end
  report_charges(title, subscription, *notes)
end

# The first try failed on the old code, and this code takes over in the middle of the 5 days.
def deploy_midway(title, retry_booked:)
  subscription = new_member(%i[declined], first_run: :missed)
  due = START + subscription.period
  lock = RecurringChargeWorker.get_sidekiq_options["lock"]
  RecurringChargeWorker.sidekiq_options(lock: :until_executed)
  travel_to(due) { subscription.charge! }
  Sidekiq::ScheduledSet.new.each { _1.delete if _1.klass == "RecurringChargeWorker" }
  travel_to(due) { subscription.reload.schedule_charge(due + 1.day) } if retry_booked
  RecurringChargeWorker.sidekiq_options(lock:)
  (0..24).each { |step| travel_to(due + step * 6.hours + 1.minute) { FindSubscriptionsWithMissingChargeWorker.perform_async(subscription.id % 10); run_due_jobs } }
  report_charges(title, subscription, "tries:    #{$stripe.attempts.size}, on day #{$stripe.attempts.map { ((_1 - due) / 1.day).round(1) }.join(', ')}")
end

only = ENV["ONLY"]&.split(",")&.map(&:to_i)
commit = `git log -1 --format=%s`.strip
puts "Code: #{commit}", "Lock: #{RecurringChargeWorker.get_sidekiq_options['lock']}#{' (changed for this run)' if ENV['LOCK']}", "Day 0 is the day the renewal is due."

scenarios = {
  1 => -> { replay("1. The card has no money, then has some on day 2", %i[declined declined paid]) },
  2 => -> { replay("2. The card never has money", %i[declined]) },
  3 => -> { replay("3. The same, but the 6-hourly safety net makes the first try", %i[declined], first_run: :missed) },
  4 => -> { replay("4. Stripe takes the money, but its answer gets lost", %i[paid_but_answer_lost paid]) },
  5 => -> { replay("5. Charged on the seller's own Stripe account, but reading it back fails", %i[paid], setup: OWN_STRIPE_ACCOUNT) },
  6 => -> { replay("6. PayPal takes the money and answers with an error", %i[paid], setup: PAYPAL_BUYER) },
  7 => -> { replay("7. The processor refuses the request itself, every time", %i[refused]) },
  8 => -> { paid = false
            replay("8. The card is declined, then the buyer pays by hand the same day", %i[declined paid], periods: 2, days: 1) do |subscription, now|
              next if paid || $stripe.attempts.empty? || now < $stripe.attempts.first + 2.hours
              paid = true
              Subscription.find(subscription.id).charge!(from_failed_charge_email: true)
            end },
  9 => -> { replay("9. A healthy membership over four renewals", %i[paid], periods: 4, days: 1) },
  10 => -> { run_together("10. Two copies of the job run at the same moment", [], []) },
  11 => -> { run_together("11. The job and the safety net run at the same moment", [], [true]) },
  12 => -> { kill_midway("12. The process is killed right after Stripe takes the money") },
  13 => -> { deploy_midway("13. Deployed while a retry was booked", retry_booked: true) },
  14 => -> { deploy_midway("14. Deployed after a retry was dropped", retry_booked: false) },
  15 => -> { replay("15. Story 4 again, but the 6-hourly safety net makes the first try", %i[paid_but_answer_lost paid], first_run: :missed) },
}
scenarios.each { |number, run| run.call if only.nil? || only.include?(number) }
