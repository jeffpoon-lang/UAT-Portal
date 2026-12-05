# UAT Portal

客戶 portal：追蹤 project 交付階段、UAT test case，之後加 UAT round、sign-off 同 maintenance ticket。
Sign-off 記錄用 Rust（`seal/`）計 SHA-256 hash chain，改過任何一條舊記錄都驗得出。

## 流程

1. 你（admin）建客戶、project、test case，撳「開 Round 1」。交 UAT 之前可以喺每條 test case 記低「IT 測試紀錄」（通過／未過、日期、備註），或者一次過將未記錄嘅全部記做通過；客喺 portal 每條旁邊見到「IT 已測通過」，未測同未過嘅唔會顯示
   每條 test case 可以揀「客戶要測」定「只係內部測」：技術嘢（權限、出錯處理、資料唔會蝕）IT 試過就夠，唔入 UAT round，客只測佢睇得明嘅功能
2. 客喺 portal 逐條剔 Pass／Fail／測唔到，寫 comment、上載截圖。客一報 Fail／測唔到，你即刻收到 email，Dashboard 都會列出邊條未回覆
3. 你改好之後喺 round 頁嗰條下面寫低「改咗乜」：round 仲開住嘅話，嗰條變返未測，客收到 email 再試；客已經交咗 round 嘅話，下一個 round 會顯示上一輪嘅問題同修正。有 fail → 客撳「提交，等 IT 修正」→ 你改好開下一個 round（客收到 email）
4. 超出合約 round 數 → 開 CR，客簽咗你撳批核，先開到新 round
5. 全部 pass → 客輸入全名、剔確認、簽署 → 出 UAT-{CLIENT}-{NNN} 證書，project 自動去 Launch，你收到 email。客 portal 顯示「下一步」（證書、IT 安排上線、之後開 ticket）；正式上線後喺 project 頁撳「已正式上線，轉做 Maintenance」
6. Sign-offs 頁撳「驗證成條 chain」→ Rust 由頭驗到尾，改過、刪過、調亂過都會報出嚟
7. 上線後（Launch／Maintenance）客開 maintenance ticket（TKT-{CLIENT}-{NNN}），揀幾急、上載截圖
8. 你記低每次處理用咗幾耐、做咗咩（客睇得到）；Dashboard 會提你有幾多張未解決、幾多張緊急
9. Tickets → 月尾報告：揀客戶同月份，列印存 PDF 寄畀客，或者對 retainer 時數
10. 客戶頁 →「設定 retainer」：月費、每月包幾多輪修改、超出每輪幾錢、通知期。「修改」ticket 計一輪，「系統故障」唔計；用晒之後客要剔確認先開到下一張修改，額外輪數自動入月尾報告（連本月應付總數），報告度仲可以寫「本月完成／下月建議」
11. 任何一方通知終止 → 客戶頁「記錄通知終止」：自動計完結日，列出交接清單，兩邊各自剔；客喺 portal「月費維護」頁剔自己嗰份
12. Retention 頁：每個已上線客戶一行，標出已通知終止、上線但未有 retainer、經常超出（建議升級）、用量偏低（主動約傾），同埋生效中月費總和

## AI 摘要（OpenAI）

Round 頁撳「用 AI 摘要同分類」：將唔 pass 嘅 comment 分成 Bug、改需求、要問清楚。有改需求會提你開 CR。

```bash
export OPENAI_API_KEY=sk-...
export OPENAI_MODEL=gpt-4o-mini   # 可選，換成你想用嘅 model
```

- 冇 key 唔會壞，只會顯示提示
- Model 輸出唔會直接信：只保留真係存在嘅 test case 編號同合法分類
- 客戶 comment 會送去 OpenAI，用真客之前記得喺合約／私隱聲明講明

## Stack

- **Rails 8.1**：portal、登入、CRUD（Postgres、Tailwind、Stimulus）
- **Rust**：`seal/` → `bin/uat-seal`，Rails 經 `SealService`（Open3 + stdin）叫佢
- 之後：OpenAI API 摘要 UAT comment

## 第一次喺 Mac 起

```bash
brew install postgresql@16 && brew services start postgresql@16
# Ruby 3.3+、Rust（rustup）要先裝好
bundle install
bin/build-seal          # build Rust binary，換機要重跑
bin/rails db:setup      # 建 DB + demo data（登入資料睇 db/seeds.rb）
bin/dev                 # http://localhost:3000
```

## Deploy（Render）

1. 將 repo push 上 GitHub
2. Render dashboard → New → Blueprint → 揀個 repo（用 `render.yaml`）
3. 填 `RAILS_MASTER_KEY`（`config/master.key` 內容）、`ADMIN_EMAIL`、`ADMIN_PASSWORD`
4. Dockerfile 會先 build Rust 再 build Rails；開 server 前自動跑 migration
5. Production 唔會落 demo data，只會用上面兩個變數建 admin
6. 想收 email 通知（客報問題、交結果、簽署；同埋通知客修正咗、開咗新 round），再填 `SMTP_ADDRESS`、`SMTP_PORT`、`SMTP_USERNAME`、`SMTP_PASSWORD`，可選 `MAIL_FROM`、`APP_HOST`。用 Gmail 嘅話：`smtp.gmail.com`、`587`、你個 email、Google 帳戶開嘅 App password。冇填就唔寄，其他功能照用

截圖存喺 `/rails/storage`，blueprint 已經掛咗永久 disk（Render 要 paid plan 先有 disk）。

## Test

```bash
bin/rails test          # Rails（包括 SealService 叫 Rust）
cd seal && cargo test   # Rust
```

## 進度（跟 build plan）

- [x] 週末 1：Rails 骨架、登入、Client / Project / TestCase、admin CRUD、階段進度條、Rust seal
- [x] 週末 2：UatRound、TestResult + 截圖、CR、Sign-off（hash chain）、Rust verify、audit 頁、Dockerfile + Render blueprint
- [x] 週末 3：Maintenance ticket + 處理記錄、Dashboard 提示、月尾報告（可列印）、AI 摘要同分類
- [x] 週末 4：GitHub Actions CI（Rust fmt／clippy／test、RuboCop、Brakeman、audit、Rails test）、英文 README + 架構圖、90 秒 demo 片（docs/demo.mp4）
- [x] 週末 5：Retainer（每月修改輪數、額外輪確認、月報應付金額、進度更新）、通知終止＋交接清單、Retention 儀表板
