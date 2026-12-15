require "test_helper"

class ConsultIntakeTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  test "public consult form renders without login" do
    get consult_path
    assert_response :success
    assert_select "html[lang=zh-HK]"
    assert_select "title", "見面前小準備 · UAT Portal"
    assert_select "form[action='#{consult_path}']"
  end

  test "public submission creates lead, enqueues admin email, and redirects to thanks" do
    assert_difference -> { ConsultLead.count }, 1 do
      assert_enqueued_emails 1 do
        post consult_path, params: {
          consult_lead: {
            name: "阿傑",
            company_or_role: "烘焙工作室",
            whatsapp: "+852 9876 5432",
            email: "kit@bake.example",
            team_size: "得我一個人",
            weekly_hours_spent: "5–10 小時",
            timeline: "未來 1–2 個月",
            budget_range: "想先解決 1 個最嘥時間嘅流程",
            notes: "想睇下點樣簡化課堂報名"
          },
          bottleneck_picks: [ "預約排期、提醒或跟進客人" ],
          bottleneck_other: "仲要手動覆收據",
          tool_picks: [ "WhatsApp / WhatsApp Business" ],
          tool_other: "PayMe"
        }
      end
    end

    assert_redirected_to thanks_consult_path
    lead = ConsultLead.find_by!(name: "阿傑")
    assert_equal "阿傑", lead.name
    assert_equal "預約排期、提醒或跟進客人\n仲要手動覆收據", lead.top_bottleneck
    assert_equal "WhatsApp / WhatsApp Business、PayMe", lead.current_tools
    assert lead.status_new_lead?

    follow_redirect!
    assert_response :success
    assert_match "多謝你抽時間填", response.body
  end

  test "public submission with missing required fields returns 422" do
    assert_no_difference -> { ConsultLead.count } do
      post consult_path, params: {
        consult_lead: {
          name: "",
          company_or_role: "",
          whatsapp: "",
          email: ""
        }
      }
    end

    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /個地方要改/
  end

  test "honeypot blocks spam without saving or sending mail" do
    assert_no_difference -> { ConsultLead.count } do
      assert_enqueued_emails 0 do
        post consult_path, params: {
          website: "https://spam.example",
          consult_lead: {
            name: "Bot",
            company_or_role: "Spam Co",
            whatsapp: "+852 0000 0000",
            top_bottleneck: "Buy SEO"
          }
        }
      end
    end

    assert_redirected_to thanks_consult_path
  end

  test "thanks page renders booking button only for valid https ZOOM1_BOOKING_URL" do
    with_env("ZOOM1_BOOKING_URL" => "https://cal.com/jeffpoon/15min") do
      get thanks_consult_path
      assert_response :success
      assert_select "a[href='https://cal.com/jeffpoon/15min']"
    end

    with_env("ZOOM1_BOOKING_URL" => "javascript:alert(1)") do
      get thanks_consult_path
      assert_response :success
      assert_select "a[href^='javascript:']", count: 0
    end
  end

  test "clients and guests cannot access admin leads inbox" do
    lead = consult_leads(:physio_clinic)

    get admin_leads_path
    assert_redirected_to new_session_path

    sign_in_as users(:two)
    get admin_leads_path
    assert_response :forbidden

    get admin_lead_path(lead)
    assert_response :forbidden

    patch admin_lead_path(lead), params: { consult_lead: { status: "won" } }
    assert_response :forbidden

    post convert_admin_lead_path(lead)
    assert_response :forbidden
  end

  test "admin can filter, update, and convert a lead into a client" do
    sign_in_as users(:one)
    lead = consult_leads(:physio_clinic)

    get admin_leads_path
    assert_response :success
    assert_match "陳生", response.body

    get admin_leads_path(filter: "won")
    assert_response :success
    assert_no_match "陳生", response.body

    patch admin_lead_path(lead), params: {
      consult_lead: { status: "zoom1_booked", notes: "約咗星期四夜晚傾" }
    }
    assert_redirected_to admin_lead_path(lead)
    assert lead.reload.status_zoom1_booked?
    assert_equal "約咗星期四夜晚傾", lead.notes

    assert_difference -> { Client.count }, 1 do
      post convert_admin_lead_path(lead), params: { client_code: "PHYSIO" }
    end
    client = lead.reload.converted_client
    assert_not_nil client
    assert_equal "PHYSIO", client.code
    assert lead.status_won?
    assert_redirected_to admin_client_path(client)
  end

  test "admin convert surfaces validation error when custom code is invalid" do
    sign_in_as users(:one)
    lead = consult_leads(:physio_clinic)

    assert_no_difference -> { Client.count } do
      post convert_admin_lead_path(lead), params: { client_code: clients(:yoga).code }
    end

    assert_redirected_to admin_lead_path(lead)
    follow_redirect!
    assert_match "未能轉為正式客戶", response.body
  end

  private
    def with_env(overrides)
      previous = overrides.keys.index_with { |k| ENV[k] }
      overrides.each { |k, v| ENV[k] = v }
      yield
    ensure
      previous.each { |k, v| ENV[k] = v }
    end
end
