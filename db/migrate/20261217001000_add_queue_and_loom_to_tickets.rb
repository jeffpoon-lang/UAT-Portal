class AddQueueAndLoomToTickets < ActiveRecord::Migration[8.1]
  def change
    add_column :tickets, :queue_position, :integer
    add_column :tickets, :loom_url, :string
    add_column :tickets, :estimated_days, :integer, default: 2, null: false
    add_index :tickets, [ :project_id, :queue_position ]
  end
end
