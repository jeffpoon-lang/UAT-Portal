module ConsultsHelper
  # 只接受 https:// 預約連結，避免未驗證外連
  def safe_booking_url
    url = ENV["ZOOM1_BOOKING_URL"].to_s.strip
    url if url.match?(%r{\Ahttps://[^\s]+\z})
  end
end
