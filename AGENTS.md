# 給 AI agent

每次改這個 Godot 專案，都要透過已連線的 `godot-mcp-toolkit` 完成，並用它確認改動。

- 改 `.gd` 用 `script_edit` 或 `script_write`，以回傳的 `valid` 為準。不要用一般檔案工具直接改腳本。
- 改場景、節點、資源用對應的 MCP 工具。不要直接改 `.tscn`。
- 確認用 `script_check`。需要時再看 `lsp_diagnostics` 或 `editor_get_console`。不要把 Godot console exe 的無畫面檢查當成這次改動的通過。
- README 裡的無畫面指令是給人用的。agent 不要拿它代替 MCP。
- `godot-mcp-toolkit` 沒連上、這次工作階段沒有需要的工具，或呼叫失敗時，先停下來問開發者。不要改走終端機、不要直接改檔，也不要繼續做下一個功能。
