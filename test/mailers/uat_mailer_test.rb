require "test_helper"

class UatMailerTest < ActionMailer::TestCase
  setup do
    @project = projects(:yoga_course)
    @round = @project.open_next_round!
    @result = @round.test_results.first
    @result.update!(status: :fail, comment: "冇收到 email")
  end

  test "problem reported goes to the admin with the client's words and a link" do
    mail = UatMailer.problem_reported(@result)
    assert_equal [ "one@example.com" ], mail.to
    assert_match "報咗 TC-01 Fail", mail.subject
    assert_match "冇收到 email", mail.body.encoded
    assert_match "/admin/projects/#{@project.id}/uat_rounds/#{@round.id}", mail.body.encoded
  end

  test "round submitted lists what failed" do
    @round.test_results.second.update!(status: :pass)
    mail = UatMailer.round_submitted(@round)
    assert_match "1 條要修正", mail.subject
    assert_match "TC-01", mail.body.encoded
  end

  test "fix recorded tells the client what changed and where to test" do
    @result.record_fix!("改咗 SMTP 設定")
    mail = UatMailer.fix_recorded(@result)
    assert_equal [ "two@example.com" ], mail.to
    assert_match "TC-01 已修正", mail.subject
    assert_match "改咗 SMTP 設定", mail.body.encoded
    assert_match "/portal/projects/#{@project.id}/uat_rounds/#{@round.id}", mail.body.encoded
  end
end
