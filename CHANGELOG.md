# 變更紀錄

本專案的版本變更紀錄。版本號沿用語意化版本（major.minor.patch）。

## [1.1.0] - 2026-12-27

### 新增

- **用量節奏預測（`SUSHI_PACE=1`，預設關閉）**：針對 5h / 7d rate limit，依視窗已過時間線性外推撞到 100% 的時刻，顯示為 `⏩HH:MM` 或 `⏩MM/DD HH:MM`；只在預估會早於 `resets_at` 時出現。資料不足、已用完、時間戳異常或舊 bash 無法格式化時間時不顯示。預設關閉，關閉時輸出與原本完全相同。
- **`--payload FILE`**：可從固定 JSON 檔讀取輸入，不必每次用管線餵 stdin，方便重現與除錯；不帶參數時仍讀 stdin，原本 Claude Code 的用法不變。檔案不存在或參數錯誤時在 stderr 印出用法並回傳 2。
- **`install.sh --write` / `--restore`**：可選擇自動備份並把 `statusLine` 原子寫入 `~/.claude/settings.json`（或 `--settings FILE` / `CLAUDE_CONFIG_DIR` 指定的檔案）。只更新最上層 `statusLine`、保留其他設定；首次寫入前備份成 `settings.json.sushi-backup`，原本沒有設定檔時留下 `.sushi-backup.absent` 標記。現有內容不是合法 JSON 物件時直接失敗、不動原檔也不留備份；`--restore` 還原一次後移除備份／標記。無參數與 `--json` 的既有輸出維持不變。
- **`install.sh --help`**：列出所有模式與預設設定檔位置。

### 文件與測試

- README 補上 `SUSHI_PACE` 參數表、線性外推公式與限制、`--payload` 固定輸入範例、`--write` / `--restore` 安裝與移除步驟。
- 回歸測試新增 pace 開關、5h / 7d 外推、邊界資料、舊 bash `date` 退回路線、`--payload`、安裝備份／保留欄位／原子寫入／非法 JSON／還原／自訂路徑等案例；CI 於 Ubuntu、macOS（bash 3.2）與 Alpine 執行。

## [1.0.0]

- 初版公開版本：Claude Code status line 的動畫壽司帶，加上 Git、模型、成本、上下文與 rate limit 指示，支援 `SUSHI_*` 環境變數與 `install.sh` 設定片段產生。
