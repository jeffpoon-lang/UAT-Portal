require "test_helper"

class ApiMailDeliveryTest < ActiveSupport::TestCase
  test "builds the Brevo payload from a multipart mail" do
    mail = Mail.new do
      from "Sitesquirrels UAT <jeff@example.com>"
      to [ "client@example.com", "boss@example.com" ]
      subject "[UAT] 已修正"
      text_part { body "改咗 SMTP" }
      html_part { content_type "text/html; charset=UTF-8"; body "<p>改咗 SMTP</p>" }
    end

    payload = BrevoDelivery.payload(mail)
    assert_equal({ email: "jeff@example.com", name: "Sitesquirrels UAT" }, payload[:sender])
    assert_equal [ { email: "client@example.com" }, { email: "boss@example.com" } ], payload[:to]
    assert_equal "[UAT] 已修正", payload[:subject]
    assert_equal "改咗 SMTP", payload[:textContent]
    assert_equal "<p>改咗 SMTP</p>", payload[:htmlContent]
  end

  test "a text-only mail from UatMailer sends textContent only" do
    project = projects(:yoga_course)
    round = project.open_next_round!
    mail = UatMailer.round_opened(round).message

    payload = BrevoDelivery.payload(mail)
    assert_equal [ { email: "two@example.com" } ], payload[:to]
    assert_match "Round 1 已經開咗", payload[:textContent]
    assert_nil payload[:htmlContent]
    assert_equal({ email: "uat-portal@example.com" }, payload[:sender])
  end

  test "builds the Resend payload from a multipart mail" do
    mail = Mail.new do
      from "Sitesquirrels UAT <jeff@example.com>"
      to [ "client@example.com" ]
      reply_to "help@example.com"
      subject "[UAT] 已修正"
      text_part { body "改咗" }
      html_part { content_type "text/html; charset=UTF-8"; body "<p>改咗</p>" }
    end

    payload = ResendDelivery.payload(mail)
    assert_equal "Sitesquirrels UAT <jeff@example.com>", payload[:from]
    assert_equal [ "client@example.com" ], payload[:to]
    assert_equal [ "help@example.com" ], payload[:reply_to]
    assert_equal "改咗", payload[:text]
    assert_equal "<p>改咗</p>", payload[:html]
  end

  test "both delivery methods are registered" do
    assert_includes ActionMailer::Base.delivery_methods.keys, :brevo
    assert_includes ActionMailer::Base.delivery_methods.keys, :resend
  end
end
