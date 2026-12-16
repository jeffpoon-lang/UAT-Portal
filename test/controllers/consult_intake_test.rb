require "test_helper"

class ConsultIntakeTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  test "API returns 503 when CONSULT_API_TOKEN is not configured" do
    with_env("CONSULT_API_TOKEN" => nil) do
      post api_consult_leads_path,
           params: { consult_lead: { name: "阿傑", company_or_role: "烘焙店", whatsapp: "+852 9876 5432", top_bottleneck: "預約排期" } },
           as: :json
      assert_response :service_unavailable
    end
  end

  test "API rejects missing or wrong bearer token" do
    with_env("CONSULT_API_TOKEN" => "super-secret-token") do
      post api_consult_leads_path,
           params: { consult_lead: { name: "阿傑", company_or_role: "烘焙店", whatsapp: "+852 9876 5432", top_bottleneck: "預約排期" } },
           as: :json
      assert_response :unauthorized

      post api_consult_leads_path,
           headers: { "Authorization" => "Bearer wrong-token" },
           params: { consult_lead: { name: "阿傑", company_or_role: "烘焙店", whatsapp: "+852 9876 5432", top_bottleneck: "預約排期" } },
           as: :json
      assert_response :unauthorized
    end
  end

  test "API creates lead and enqueues admin email with valid bearer token" do
    with_env("CONSULT_API_TOKEN" => "super-secret-token") do
      assert_difference -> { ConsultLead.count }, 1 do
        assert_enqueued_emails 1 do
          post api_consult_leads_path,
               headers: { "Authorization" => "Bearer super-secret-token" },
               params: {
                 consult_lead: {
                   name: "阿傑",
                   company_or_role: "烘焙工作室",
                   whatsapp: "+852 9876 5432",
                   instagram: "kit.bakes",
                   email: "kit@bake.example",
                   team_size: "得我一個人",
                   top_bottleneck: "想開線上課程，但卡喺上架、銷售頁、收款或者自動跟進",
                   weekly_hours_spent: "5–10 小時",
                   current_tools: "WhatsApp（個人版）、Instagram",
                   ai_tools: "ChatGPT、Gemini",
                   ai_paid_status: "只係用免費版",
                   timeline: "未來 1–2 個月",
                   budget_range: "想先解決 1 個最嘥時間嘅流程",
                   notes: "想睇下點樣簡化課堂報名"
                 }
               },
               as: :json
        end
      end

      assert_response :created
      body = response.parsed_body
      assert_equal true, body["ok"]
      assert_not_nil body["id"]

      lead = ConsultLead.find(body["id"])
      assert_equal "阿傑", lead.name
      assert_equal "@kit.bakes", lead.instagram
      assert_equal "ChatGPT、Gemini", lead.ai_tools
      assert_equal "只係用免費版", lead.ai_paid_status
      assert_equal "kit@bake.example", lead.email
      assert lead.status_new_lead?
    end
  end

  test "API returns 422 with errors when required fields are missing" do
    with_env("CONSULT_API_TOKEN" => "super-secret-token") do
      assert_no_difference -> { ConsultLead.count } do
        post api_consult_leads_path,
             headers: { "Authorization" => "Bearer super-secret-token" },
             params: { consult_lead: { name: "", company_or_role: "", whatsapp: "", email: "" } },
             as: :json
      end

      assert_response :unprocessable_entity
      body = response.parsed_body
      assert_equal false, body["ok"]
      assert body["errors"].any?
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
      overrides.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
      yield
    ensure
      previous.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    end
end
