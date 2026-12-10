# 關鍵路徑 Selector

用 `Playwright:*` 驗證畫面時,依這份對照表確認元素存在。優先使用語意化的 role / text selector,CSS class 只在沒有語意化選項時使用——class 名稱容易在改樣式時變動,誤判成「頁面壞了」。

每個路徑的驗證方式:開啟頁面 → 逐項確認「必須存在」的元素 → 確認 console 沒有 error → 截圖存證。

## `/` 首頁

| 檢查項目 | Selector | 說明 |
| --- | --- | --- |
| 頁面已渲染 | `#task-card-preview` | React 掛載失敗時整個 `#root` 會是空的,這一項就抓得到 |
| Task Card 區塊標題 | `getByRole('heading', { name: 'Task Card' })` | |
| 卡片本體 | `article.ds-task-card` | 卡片元件的根節點 |
| 卡片封面圖 | `.ds-task-card__cover` | 另需確認 `naturalWidth > 0`,避免圖片 404 但元素還在 |
| 卡片標題 | `.ds-task-card__title` | |
| 卡片日期 | `time.ds-task-card__date` | |
| 成員頭像堆疊 | `[aria-label="Assignees"]` | |
| 狀態 Badge | `.ds-task-card__footer .ds-badge` | 文字內容應與資料一致 |
| 計數器按鈕 | `getByRole('button', { name: /count is/i })` | 點一下數字要遞增,確認 JS bundle 有正常執行 |
| 文件區塊 | `#docs` | |
| 社群區塊 | `#social` | |

### 互動驗證(確認 JS 沒掛)

點擊 `button.counter`,按鈕文字中的數字應由 `0` 變成 `1`。這是最便宜的「bundle 有沒有正常載入」檢查——靜態 HTML 存在但 hydration 失敗時,只看元素存在會誤判成正常。

## `/api/health`

由 `scripts/smoke-test.sh` 以 curl 檢查,不需要開瀏覽器。預期 HTTP 200。

## 判讀原則

- **元素不存在** → 視為 FAIL,並記下是哪一項。
- **元素存在但內容為空**(例如標題是空字串) → 視為 FAIL,通常是資料層問題而非部署問題,要在報告中區分。
- **console 出現 error** → 記錄訊息全文,與階段二的 runtime log 比對是否為同一個錯誤。
- **只有樣式跑掉、元素都在** → 不算 FAIL,列為「需人工確認」並附截圖,由使用者判斷。

## 維護提醒

這份清單對應 `src/App.tsx` 與 `src/components/` 目前的結構。改動這些元件的 class 或 aria-label 時,同步更新本檔,否則驗證會出現假警報,久了就沒人相信報告了。
