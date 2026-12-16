require "test_helper"

class ConsultLeadTest < ActiveSupport::TestCase
  test "requires name, role, bottleneck, and at least one contact method" do
    lead = ConsultLead.new
    assert_not lead.valid?
    assert lead.errors.include?(:name)
    assert lead.errors.include?(:company_or_role)
    assert lead.errors.include?(:top_bottleneck)
    assert lead.errors.include?(:whatsapp)
  end

  test "valid with whatsapp only and normalizes email and instagram when provided" do
    lead = ConsultLead.new(
      name: "  May  ",
      company_or_role: "  線上課程導師 ",
      whatsapp: " +852 6123 4567 ",
      instagram: " https://instagram.com/may.creates/?hl=en ",
      email: "  MAY@Example.COM ",
      top_bottleneck: "想開線上課程，但卡喺上架、銷售頁、收款或者自動跟進"
    )
    assert lead.valid?
    assert_equal "May", lead.name
    assert_equal "線上課程導師", lead.company_or_role
    assert_equal "+852 6123 4567", lead.whatsapp
    assert_equal "@may.creates", lead.instagram
    assert_equal "may.creates", lead.instagram_handle
    assert_equal "may@example.com", lead.email
  end

  test "rejects malformed email" do
    lead = ConsultLead.new(
      name: "阿明",
      company_or_role: "音樂室",
      email: "not-an-email",
      top_bottleneck: "預約排期"
    )
    assert_not lead.valid?
    assert lead.errors.include?(:email)
  end

  test "convert_to_client! creates client, marks lead won, and is idempotent" do
    lead = consult_leads(:physio_clinic)

    assert_difference -> { Client.count }, 1 do
      client = lead.convert_to_client!
      assert_equal "物理治療診所", client.name
      assert_equal "chan@physio.example", client.contact_email
      assert_match(/\A[A-Z0-9]{2,12}\z/, client.code)
      assert lead.reload.status_won?
      assert_equal client, lead.converted_client
    end

    assert_no_difference -> { Client.count } do
      lead.convert_to_client!
    end
  end

  test "convert_to_client! handles custom code and avoids duplicate auto-generated codes" do
    lead1 = ConsultLead.create!(
      name: "Alex",
      company_or_role: "Acme Studio",
      whatsapp: "+852 9000 0001",
      top_bottleneck: "自動報價"
    )
    lead2 = ConsultLead.create!(
      name: "Alex",
      company_or_role: "Acme Studio",
      whatsapp: "+852 9000 0002",
      top_bottleneck: "自動覆客"
    )

    client1 = lead1.convert_to_client!(code: "ACME")
    assert_equal "ACME", client1.code

    client2 = lead2.convert_to_client!
    assert_not_equal client1.code, client2.code
    assert_match(/\A[A-Z0-9]{2,12}\z/, client2.code)
  end
end
