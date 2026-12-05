# client_tests：呢條 test case 要唔要客戶喺 UAT 測。技術嘢 IT 內部試過就夠，唔使客做多次。
# fix_note / fixed_at：客報 Fail 或者測唔到之後，IT 寫低改咗乜，客喺 portal 睇到再測。
class AddClientTestsAndFixNotes < ActiveRecord::Migration[8.1]
  def change
    add_column :test_cases, :client_tests, :boolean, null: false, default: true
    add_column :test_results, :fix_note, :text
    add_column :test_results, :fixed_at, :datetime
  end
end
