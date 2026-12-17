class AddAcceptanceCriteriaToTickets < ActiveRecord::Migration[8.1]
  def change
    add_column :tickets, :acceptance_criteria, :text
  end
end
