class AddHealthStatusToSystemLinks < ActiveRecord::Migration[8.1]
  def change
    change_table :system_links, bulk: true do |t|
      t.integer :health_status, default: 0, null: false
      t.datetime :last_checked_at
      t.text :uptime_note
    end
  end
end
