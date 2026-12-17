class AddBuffetModeAndPausesToRetainerPlans < ActiveRecord::Migration[8.1]
  def change
    change_table :retainer_plans, bulk: true do |t|
      t.integer :plan_mode, default: 0, null: false
      t.integer :max_active_tickets, default: 1, null: false
      t.string :stripe_customer_id
      t.string :stripe_subscription_id
      t.string :stripe_status
    end

    create_table :retainer_pauses do |t|
      t.references :retainer_plan, null: false, foreign_key: true
      t.date :paused_on, null: false
      t.date :resumed_on
      t.text :reason

      t.timestamps
    end

    add_index :retainer_pauses, [ :retainer_plan_id, :paused_on ]
  end
end
