class CreateConsultLeads < ActiveRecord::Migration[8.1]
  def change
    create_table :consult_leads do |t|
      t.string :name, null: false
      t.string :company_or_role, null: false
      t.string :email
      t.string :whatsapp
      t.string :instagram
      t.string :team_size
      t.text :top_bottleneck, null: false
      t.string :weekly_hours_spent
      t.text :current_tools
      t.text :ai_tools
      t.string :ai_paid_status
      t.string :timeline
      t.string :budget_range
      t.text :notes
      t.integer :status, default: 0, null: false
      t.references :converted_client, foreign_key: { to_table: :clients }

      t.timestamps
    end

    add_index :consult_leads, :status
    add_index :consult_leads, :created_at
  end
end
