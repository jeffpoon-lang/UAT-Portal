class ApplicationMailer < ActionMailer::Base
  # Gmail SMTP 要用返個帳戶自己嘅地址做寄件人
  default from: -> { ENV["MAIL_FROM"].presence || ENV["SMTP_USERNAME"].presence || "uat-portal@example.com" }
  layout "mailer"
end
