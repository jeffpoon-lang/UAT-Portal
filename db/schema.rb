# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_20_001000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_db_files", force: :cascade do |t|
    t.string "ref", null: false
    t.binary "data", null: false
    t.datetime "created_at", null: false
    t.index ["ref"], name: "index_active_storage_db_files_on_ref", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "change_requests", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "doc_number", null: false
    t.text "description", null: false
    t.integer "extra_rounds", default: 1, null: false
    t.integer "quote_hkd"
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["doc_number"], name: "index_change_requests_on_doc_number", unique: true
    t.index ["project_id"], name: "index_change_requests_on_project_id"
  end

  create_table "clients", force: :cascade do |t|
    t.string "name", null: false
    t.string "code", null: false
    t.string "contact_email"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_clients_on_code", unique: true
  end

  create_table "consult_leads", force: :cascade do |t|
    t.string "name", null: false
    t.string "company_or_role", null: false
    t.string "email"
    t.string "whatsapp"
    t.string "instagram"
    t.string "team_size"
    t.text "top_bottleneck", null: false
    t.string "weekly_hours_spent"
    t.text "current_tools"
    t.text "ai_tools"
    t.string "ai_paid_status"
    t.string "timeline"
    t.string "budget_range"
    t.text "notes"
    t.integer "status", default: 0, null: false
    t.bigint "converted_client_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["converted_client_id"], name: "index_consult_leads_on_converted_client_id"
    t.index ["created_at"], name: "index_consult_leads_on_created_at"
    t.index ["status"], name: "index_consult_leads_on_status"
  end

  create_table "external_sign_offs", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.integer "position", default: 0, null: false
    t.string "scope"
    t.string "title", null: false
    t.text "statement"
    t.string "signer_name", null: false
    t.date "signed_on", null: false
    t.string "countersigned_by"
    t.boolean "final", default: false, null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_external_sign_offs_on_project_id"
  end

  create_table "handover_items", force: :cascade do |t|
    t.bigint "retainer_plan_id", null: false
    t.integer "position", default: 0, null: false
    t.string "title", null: false
    t.integer "side", default: 0, null: false
    t.datetime "done_at"
    t.bigint "done_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["done_by_id"], name: "index_handover_items_on_done_by_id"
    t.index ["retainer_plan_id"], name: "index_handover_items_on_retainer_plan_id"
  end

  create_table "monthly_updates", force: :cascade do |t|
    t.bigint "client_id", null: false
    t.date "month", null: false
    t.text "done_summary"
    t.text "next_steps"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["client_id", "month"], name: "index_monthly_updates_on_client_id_and_month", unique: true
    t.index ["client_id"], name: "index_monthly_updates_on_client_id"
  end

  create_table "projects", force: :cascade do |t|
    t.bigint "client_id", null: false
    t.string "name", null: false
    t.integer "phase", default: 0, null: false
    t.integer "max_uat_rounds", default: 3, null: false
    t.date "maintenance_start_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "support_notes"
    t.index ["client_id"], name: "index_projects_on_client_id"
  end

  create_table "retainer_pauses", force: :cascade do |t|
    t.bigint "retainer_plan_id", null: false
    t.date "paused_on", null: false
    t.date "resumed_on"
    t.text "reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["retainer_plan_id", "paused_on"], name: "index_retainer_pauses_on_retainer_plan_id_and_paused_on"
    t.index ["retainer_plan_id"], name: "index_retainer_pauses_on_retainer_plan_id"
  end

  create_table "retainer_plans", force: :cascade do |t|
    t.bigint "client_id", null: false
    t.integer "monthly_fee_hkd", null: false
    t.integer "included_rounds", default: 3, null: false
    t.integer "extra_round_hkd", default: 500, null: false
    t.date "starts_on", null: false
    t.integer "notice_days", default: 30, null: false
    t.string "quote_ref"
    t.date "notice_given_on"
    t.integer "notice_given_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "plan_mode", default: 0, null: false
    t.integer "max_active_tickets", default: 1, null: false
    t.string "stripe_customer_id"
    t.string "stripe_subscription_id"
    t.string "stripe_status"
    t.index ["client_id"], name: "index_retainer_plans_on_client_id", unique: true
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "sign_offs", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "uat_round_id", null: false
    t.bigint "signed_by_id", null: false
    t.string "signer_name", null: false
    t.datetime "signed_at", null: false
    t.string "doc_number", null: false
    t.text "payload_json", null: false
    t.string "digest", null: false
    t.string "prev_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["digest"], name: "index_sign_offs_on_digest", unique: true
    t.index ["doc_number"], name: "index_sign_offs_on_doc_number", unique: true
    t.index ["project_id"], name: "index_sign_offs_on_project_id"
    t.index ["signed_by_id"], name: "index_sign_offs_on_signed_by_id"
    t.index ["uat_round_id"], name: "index_sign_offs_on_uat_round_id", unique: true
  end

  create_table "system_links", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.integer "kind", default: 0, null: false
    t.integer "position", default: 0, null: false
    t.string "label", null: false
    t.string "url"
    t.string "account_owner"
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "health_status", default: 0, null: false
    t.datetime "last_checked_at"
    t.text "uptime_note"
    t.index ["project_id"], name: "index_system_links_on_project_id"
  end

  create_table "test_cases", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "code", null: false
    t.string "title", null: false
    t.text "steps"
    t.text "expected"
    t.integer "source", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "it_status", default: 0, null: false
    t.text "it_note"
    t.date "it_tested_on"
    t.boolean "client_tests", default: true, null: false
    t.index ["project_id", "code"], name: "index_test_cases_on_project_id_and_code", unique: true
    t.index ["project_id"], name: "index_test_cases_on_project_id"
  end

  create_table "test_results", force: :cascade do |t|
    t.bigint "uat_round_id", null: false
    t.bigint "test_case_id", null: false
    t.integer "status", default: 0, null: false
    t.text "comment"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "fix_note"
    t.datetime "fixed_at"
    t.index ["test_case_id"], name: "index_test_results_on_test_case_id"
    t.index ["uat_round_id", "test_case_id"], name: "index_test_results_on_uat_round_id_and_test_case_id", unique: true
    t.index ["uat_round_id"], name: "index_test_results_on_uat_round_id"
  end

  create_table "ticket_logs", force: :cascade do |t|
    t.bigint "ticket_id", null: false
    t.bigint "user_id", null: false
    t.date "logged_on", null: false
    t.integer "minutes", default: 0, null: false
    t.text "note", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["logged_on"], name: "index_ticket_logs_on_logged_on"
    t.index ["ticket_id"], name: "index_ticket_logs_on_ticket_id"
    t.index ["user_id"], name: "index_ticket_logs_on_user_id"
  end

  create_table "tickets", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "opened_by_id", null: false
    t.string "doc_number", null: false
    t.string "title", null: false
    t.text "body", null: false
    t.integer "priority", default: 1, null: false
    t.integer "status", default: 0, null: false
    t.datetime "resolved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "kind", default: 0, null: false
    t.boolean "extra_round", default: false, null: false
    t.datetime "extra_round_confirmed_at"
    t.integer "queue_position"
    t.string "loom_url"
    t.integer "estimated_days", default: 2, null: false
    t.text "acceptance_criteria"
    t.index ["doc_number"], name: "index_tickets_on_doc_number", unique: true
    t.index ["opened_by_id"], name: "index_tickets_on_opened_by_id"
    t.index ["project_id", "queue_position"], name: "index_tickets_on_project_id_and_queue_position"
    t.index ["project_id"], name: "index_tickets_on_project_id"
    t.index ["status"], name: "index_tickets_on_status"
  end

  create_table "uat_rounds", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.integer "number", null: false
    t.integer "status", default: 0, null: false
    t.datetime "opened_at", null: false
    t.datetime "closed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "ai_summary"
    t.datetime "ai_summarised_at"
    t.index ["project_id", "number"], name: "index_uat_rounds_on_project_id_and_number", unique: true
    t.index ["project_id"], name: "index_uat_rounds_on_project_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "role", default: 1, null: false
    t.bigint "client_id"
    t.index ["client_id"], name: "index_users_on_client_id"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "change_requests", "projects"
  add_foreign_key "consult_leads", "clients", column: "converted_client_id"
  add_foreign_key "external_sign_offs", "projects"
  add_foreign_key "handover_items", "retainer_plans"
  add_foreign_key "handover_items", "users", column: "done_by_id"
  add_foreign_key "monthly_updates", "clients"
  add_foreign_key "projects", "clients"
  add_foreign_key "retainer_pauses", "retainer_plans"
  add_foreign_key "retainer_plans", "clients"
  add_foreign_key "sessions", "users"
  add_foreign_key "sign_offs", "projects"
  add_foreign_key "sign_offs", "uat_rounds"
  add_foreign_key "sign_offs", "users", column: "signed_by_id"
  add_foreign_key "system_links", "projects"
  add_foreign_key "test_cases", "projects"
  add_foreign_key "test_results", "test_cases"
  add_foreign_key "test_results", "uat_rounds"
  add_foreign_key "ticket_logs", "tickets"
  add_foreign_key "ticket_logs", "users"
  add_foreign_key "tickets", "projects"
  add_foreign_key "tickets", "users", column: "opened_by_id"
  add_foreign_key "uat_rounds", "projects"
  add_foreign_key "users", "clients"
end
