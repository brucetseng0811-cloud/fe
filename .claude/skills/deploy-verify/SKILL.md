---
name: deploy-verify
description: 驗證一次部署是否真的上線且沒壞 — 依序檢查 PR 合併狀態與 CI、Vercel 部署 commit 是否對應、部署狀態、線上實際服務的是不是這筆部署、runtime error log、關鍵路徑冒煙測試,最後產出上線報告。當使用者說「幫我驗證這次上線」、「這次部署有沒有問題」、「剛剛那個 PR 上去了嗎」、「線上好像壞了是不是剛剛那次部署」、「確認一下 deploy 狀態」時使用。只要使用者在講「上線 / 部署 / deploy / release 之後有沒有問題」,即使沒有明講「驗證」兩個字,也要使用這個 skill。
allowed-tools: Read, Bash, GitHub:*, Vercel:*, Playwright:*
---

# 部署驗證

驗證一次部署的目的有兩個:確認改動真的上線,以及確認上線後沒有壞掉。這兩件事的答案都來自「證據鏈」——PR → commit → deployment → **線上實際服務的產物** → runtime log → 實際頁面。任何一環斷掉,結論就不成立,所以階段一必須照順序走完,不要因為看起來沒問題就跳過。

特別留意倒數第三環:**部署狀態 READY 不等於使用者看得到這次改動**。Vercel 可以部署成功、`get_deployment` 回報的 `alias` 欄位也掛著正式網域,但正式網域實際服務的仍是上一筆部署(例如事後做過 rollback)。這是最常見、也最容易被誤判成「一切正常」的失敗模式,所以步驟 4 不能省。

## 開始前先確認

- 目標 PR 編號與 repo(`owner/repo`)。使用者沒講就先問,或用 `git log`、`gh pr list` 推測後向使用者確認。
- Vercel 的 project / team 資訊。不確定時先用 `Vercel:list_projects` 或 `Vercel:list_teams` 取得。

MCP 工具一律用完整名稱呼叫,例如 `GitHub:pull_request_read`、`Vercel:list_deployments`。

---

## 階段一:改動是否真的出現在使用者眼前(嚴格照順序,不跳步)

### 1. 確認 PR 已合併且 CI 通過

用 `GitHub:pull_request_read`(`method: get`)讀取目標 PR,取得 `merged` 與合併時間;再用 `method: get_check_runs` 取得 CI 狀態。merge commit sha 若沒回傳,用 `GitHub:list_commits` 查目標分支最新的 merge commit 補上。

記下 merge commit sha,這是後面比對部署的唯一依據。

- PR 尚未合併 → 直接回報「這次改動根本還沒上線」,結束流程。
- CI 有紅燈 → 記錄失敗的 check 名稱,繼續往下走(合併後仍可能已部署),但要在報告中明說。
- **`check_runs` 總數為 0 → 寫「未設定 CI」,不要寫「CI 通過」**。沒有人檢查跟檢查後沒問題是兩件事。

### 2. 確認部署對應正確的 commit

用 `Vercel:list_deployments` 取得該 project 最近的部署清單,找出 `meta.githubCommitSha` 等於步驟 1 merge commit 的那筆。

- 找不到對應 commit → 表示這次改動沒有觸發部署,或部署被別的 commit 蓋掉。回報實際線上是哪個 commit,結束流程。
- 找到多筆 → 取最新的一筆,其餘在報告中列為「同 commit 的重試部署」。

記下該部署的 id、`url`、`target`,以及 `ready` 時間戳(後面撈 log 要用)。

### 3. 等待部署狀態變成 ready

用 `Vercel:get_deployment` 查該 deployment:

- `READY` → 進入步驟 4。
- `BUILDING` / `QUEUED` / `INITIALIZING` → 間隔約 20 秒重查,最多重試 10 次。仍未 ready 就回報「部署仍在進行中」並結束。
- `ERROR` / `CANCELED` → 用 `Vercel:get_deployment_build_logs` 撈 build log,只取最後 100 行、優先讀 error 層級的訊息,找出第一個真正的錯誤原因(通常是 type error、缺套件、環境變數未設定)。回報後結束流程,不需再跑後面的階段。

### 4. 確認線上服務的真的是這筆部署

`get_deployment` 回傳的 `alias` 欄位只說明「這筆部署被指派過哪些網域」,不保證那些網域**現在**指向它,`aliasError: null` 也一樣不保證。要證明,必須實際比對兩邊送出的產物。

做法是比對 **build 指紋**——index.html 引用的 JS/CSS 檔名。現代打包工具會把 content hash 寫進檔名,所以檔名不同就代表產物不同。

先用 `Vercel:get_access_to_vercel_url` 取得該部署專屬網址的通行連結(Deployment Protection 會讓未帶憑證的請求收到 302/401,那不是應用壞掉),然後交給步驟 6 的腳本一起比對。

指紋不一致時,再多做一件事來排除 CDN 快取:直接請求目標部署的 bundle 路徑(例如 `/assets/index-<hash>.js`)。**回 404 代表那份產物根本不在正式網域背後的部署上,是 alias 沒切換,不是快取沒更新**;回 200 才需要考慮快取。

判定 alias 沒切換時,把「使用者現在看到的是哪一筆部署 / 哪個 commit」查出來寫進報告——這是使用者接下來要決定 promote 還是 rollback 的依據。

---

## 階段二:線上有沒有新增錯誤

### 5. 撈 runtime error

先用 `Vercel:get_runtime_errors`(預先聚合、不會逾時,最多回溯 7 天)看有沒有錯誤叢集;需要看個別 log 行時再用 `Vercel:get_runtime_logs`。

**務必限縮查詢條件**,否則回傳量很容易超過 25000 token 上限,一次爆掉整個 context:

- `level` 限定為 `error`(不要撈 info / warning)
- **時間範圍以步驟 2 的 `ready` 時間為錨點**,取部署完成後那一段(例如一小時),不是「最近一小時」。部署可能是好幾天前的事,撈「現在」只會反映當下狀況,答不出「是不是這次部署造成的」
- 綁定步驟 2 的 deployment id,不要跨部署撈
- 設定 `limit`(例如 100),並優先用 `group_by`(`level` / `statusCode` / `requestPath`)拿計數,確定有東西再撈明細

如果第一次查詢就回傳過大或被截斷,把時間範圍縮短再查一次,不要直接放寬條件重試。

拿到 log 後**按錯誤訊息分組**,每組記錄:訊息、出現次數、首次與最後出現時間、影響的路徑。判斷歸屬:

- 首次出現時間晚於部署完成時間 → 高度可疑,列為「新增錯誤」。
- 部署前就存在、頻率沒有明顯上升 → 列為「既有錯誤」,不算這次部署的鍋,但仍在報告中提一句。
- 無法判斷首次出現時間 → 用 `Vercel:list_deployments` 找上一個成功的部署,對同樣長度的時間窗撈一次作為對照組。

**查無錯誤時,先確認這個專案到底有沒有 runtime log 這個訊號源**。純靜態站台(Vite / CRA 這類沒有 serverless function 的 SPA)本來就不會產生 runtime log,`group_by` 回空表代表「沒有訊號源」而不是「跑過但沒出錯」;前端的 console error 也不會進到這裡。這種情況要在報告中寫「此專案無 runtime log 訊號源,這一項不構成健康證據」,不要拿它當作沒問題的佐證。

使用者是因為「線上出問題」才來的話,這一段是重點,要花時間比對;若只是例行驗證上線且確實有 log 訊號源、錯誤數為 0,可以簡短帶過。

---

## 階段三:關鍵路徑與報告

### 6. 執行冒煙測試

```bash
bash .claude/skills/deploy-verify/scripts/smoke-test.sh "<使用者實際會連的網址>" "<步驟 4 拿到的部署專屬連結>"
```

腳本會檢查首頁、比對 build 指紋(完成步驟 4 的驗證)、並在專案確實有 API route 時才檢查 `/api/health`。第二個參數省略會跳過指紋比對,等於放掉最重要的那項檢查,除非拿不到通行連結否則不要省。

腳本通過後,若需要確認畫面真的有渲染出來,再用 `Playwright:*` 開啟該網址,依 `references/selectors.md` 的 selector 確認關鍵元素存在,並截圖存證。

只有在下列情況才需要動用 Playwright:使用者回報的是畫面問題、這次 PR 改的是 UI、或 curl 通過但仍不確定頁面是否正常渲染。純後端改動不必開瀏覽器。

沒有 Playwright 可用時,退而求其次:抓下線上的 JS/CSS bundle,`grep` 這次 PR 新增的 class name 或字串。找不到就是改動沒生效——這對「改動有沒有上線」的證明力比開瀏覽器更直接,但要在報告中註明沒有做實際渲染驗證。

### 7. 產出上線報告

用這個結構輸出:

```markdown
## 上線報告:PR #<編號> <標題>

**結論**:<正常上線 / 部署成功但改動未生效 / 上線但有疑慮 / 部署失敗 / 尚未上線>

### 部署狀態
- PR 合併:<是/否>,commit `<sha 前 7 碼>`
- CI:<通過 / 失敗的 check 名稱 / 未設定>
- Vercel 部署:`<deployment id>`,狀態 `<READY/ERROR>`,完成於 <時間>
- 部署 commit 與 PR merge commit:<一致 / 不一致,說明>
- 線上實際服務的部署:<與目標一致 / 不一致 —— 使用者現在看到的是哪一筆、哪個 commit>

### 錯誤狀況
- 查詢範圍:<以部署完成時間為錨點的區間>,level=error
- 新增錯誤:<無 / 逐項列出訊息、次數、影響路徑>
- 既有錯誤:<無 / 摘要>
- <若無 runtime log 訊號源,在此註明這一項不構成健康證據>

### 關鍵路徑
- 首頁:<PASS/FAIL>
- build 指紋比對:<PASS/FAIL/SKIP,附兩邊檔名>
- <其他有測的路徑>:<PASS/FAIL/不適用及原因>

### 建議動作
<沒問題就寫「無需處理」;有問題就寫具體下一步,例如把 alias promote 到哪個 deployment、rollback 到哪一筆、要看哪段 log>
```

流程中途結束(PR 未合併、部署失敗等)時,一樣輸出這份報告,把未執行的段落標成「未執行(原因)」,不要留白讓人以為檢查過了。

---

## 判斷原則

- **只回報有證據的結論**。沒撈到 log 就寫「未查到錯誤紀錄」,不要寫「沒有錯誤」;檢查不適用就寫「不適用及原因」,不要寫 PASS 也不要寫 FAIL。這些差別對讀報告的人意義完全不同。
- **不要自行 rollback、promote 或重新部署**。這類動作影響線上使用者,提出建議即可,由使用者決定。
- **不確定就講不確定**,並說明缺哪一項資訊才能下結論。部署驗證的價值在於誠實,錯誤的「一切正常」比沒有報告更糟。

## 參考檔案

- `references/selectors.md` — 關鍵路徑的 Playwright selector,需要開瀏覽器驗證畫面時再讀。
- `scripts/smoke-test.sh` — 冒煙測試腳本,`--help` 用法寫在檔案開頭註解。
