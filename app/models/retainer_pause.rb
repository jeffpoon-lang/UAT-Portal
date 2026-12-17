# 訂閱暫停紀錄：記低每次暫停開始日、恢復日同原因，每年設上限防濫用
class RetainerPause < ApplicationRecord
  belongs_to :retainer_plan

  scope :active, -> { where(resumed_on: nil) }
  scope :in_year, ->(year) { where(paused_on: Date.new(year, 1, 1)..Date.new(year, 12, 31)) }

  validates :paused_on, presence: true
  validate :resumed_on_not_before_paused_on

  def active? = resumed_on.nil?

  private
    def resumed_on_not_before_paused_on
      return if paused_on.nil? || resumed_on.nil? || resumed_on >= paused_on

      errors.add(:resumed_on, "唔可以早過暫停日期")
    end
end
