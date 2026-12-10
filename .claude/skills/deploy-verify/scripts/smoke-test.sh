#!/usr/bin/env bash
#
# 用法:
#   smoke-test.sh <目標 URL> [部署專屬 URL]
#
#   目標 URL       使用者實際會連到的位址,例如 https://hahow-fe.vercel.app
#   部署專屬 URL   這次要驗證的那筆部署的專屬位址(含 _vercel_share token)。
#                  有給的話會比對兩邊的 build 指紋,確認線上服務的真的是這筆部署。
#
# 離開碼: 0 = 全部通過(含合理跳過);1 = 有檢查失敗

set -uo pipefail

URL="${1:?需要目標 URL 作為第一個參數}"
DEPLOY_URL="${2:-}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
FAILED=0

# 取出 index.html 引用的 JS/CSS 檔名。Vite/Next 等工具會把 content hash 寫進檔名,
# 所以這串檔名就是 build 指紋 —— 兩個位址指紋不同,代表服務的是不同份建置產物。
#
# 帶 _vercel_share token 的連結會先 302 到 Vercel 的授權端點種 cookie 再導回來,
# 所以需要真的 cookie jar(-b 與 -c 都要),否則會抓到 Vercel 的登入頁而不是站台本身。
build_fingerprint() {
  local url="$1" jar html final_url
  jar="$(mktemp)"
  html="$(curl -sf --compressed -L --max-time 15 \
            -b "$jar" -c "$jar" \
            -w '\n__FINAL_URL__%{url_effective}' \
            "$url" 2>/dev/null)"
  rm -f "$jar"

  final_url="$(printf '%s' "$html" | sed -n 's/^__FINAL_URL__//p' | tail -1)"
  # 被導去 vercel.com 表示沒通過保護,抓到的是登入頁,指紋沒有意義
  case "$final_url" in
    https://vercel.com/*) echo "__AUTH_WALL__"; return ;;
  esac

  printf '%s' "$html" \
    | grep -oE '(src|href)="[^"]*\.(js|css)"' \
    | sed -E 's/.*"(.*)"/\1/' \
    | sed -E 's#.*/##' \
    | sort -u
}

echo "== 檢查首頁 =="
if ! curl -sf --max-time 10 "$URL" > /dev/null; then
  echo "FAIL: 首頁無法存取"
  echo "可能原因: 有 Deployment Protection,請先用 Vercel:get_access_to_vercel_url 取得通行連結"
  exit 1
fi
echo "PASS: 首頁回應正常"

echo "== 檢查線上服務的是不是目標部署 =="
if [ -z "$DEPLOY_URL" ]; then
  echo "SKIP: 未提供部署專屬 URL,無法比對 build 指紋"
  echo "      這一項會漏掉「部署成功但 alias 沒切過去」的情況,建議補上第二個參數"
else
  LIVE_FP="$(build_fingerprint "$URL")"
  DEPLOY_FP="$(build_fingerprint "$DEPLOY_URL")"
  if [ "$DEPLOY_FP" = "__AUTH_WALL__" ] || [ -z "$DEPLOY_FP" ]; then
    echo "FAIL: 抓不到部署專屬 URL 的 build 指紋(被導向 Vercel 登入頁或無回應)"
    echo "可能原因: share token 過期或已被後續呼叫取代,重新用 Vercel:get_access_to_vercel_url 取一次"
    FAILED=1
  elif [ "$LIVE_FP" = "$DEPLOY_FP" ]; then
    echo "PASS: build 指紋一致"
    echo "$LIVE_FP" | sed 's/^/      /'
  else
    echo "FAIL: build 指紋不一致 —— 線上服務的不是這筆部署"
    echo "可能原因: production alias 沒指向這筆部署(常見於事後做過 rollback / promote 別筆)"
    echo "  線上 ($URL):"
    echo "$LIVE_FP" | sed 's/^/      /'
    echo "  目標部署:"
    echo "$DEPLOY_FP" | sed 's/^/      /'
    FAILED=1
  fi
fi

echo "== 檢查 API 健康狀態 =="
# 沒有 API route 的純靜態站台本來就不會有 /api/health,回 404 是正常的。
# 不先判斷就一律檢查會產生假警報,久了沒人相信報告。
HAS_API=0
for d in api src/app/api src/pages/api app/api pages/api; do
  [ -d "$REPO_ROOT/$d" ] && HAS_API=1 && break
done

if [ "$HAS_API" -eq 0 ]; then
  echo "SKIP: 專案沒有 API route 目錄(純靜態站台),不適用"
elif ! curl -sf --max-time 10 "$URL/api/health" > /dev/null; then
  echo "FAIL: /api/health 沒有回應"
  echo "可能原因: serverless function 冷啟動、部署未完成,或該專案沒有 /api/health 這個端點"
  FAILED=1
else
  echo "PASS: /api/health 回應正常"
fi

echo
if [ "$FAILED" -eq 0 ]; then
  echo "PASS: 全部檢查通過"
else
  echo "FAIL: 有檢查未通過,詳見上方"
fi
exit "$FAILED"
