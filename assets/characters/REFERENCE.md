# 球員圖像參考

每個角色只做兩張圖，都在本機 Aseprite 裡做。不要做場上的跑、傳、接、擋、倒地，也不要生成動作影片。

| 圖 | 檔案 | 用在哪 |
| --- | --- | --- |
| 立繪 | `portrait.png` | 名冊、訓練、招募、先發。全身，朝右 |
| 圓頭 | `head.png` | 比賽。64×64，圓形，圓外透明。場上畫成直徑 32 的小頭 |

沒有 `head.png` 的人，比賽裡仍是色塊圓。

風格以 `qb_shou/portrait.png` 為準：16-bit 像素，粗黑邊，大眼睛，頭身比例跟他一樣。初代閃電十一人那種運動員。球衣、髮色隨這個人變。閃電紋只屬於閃光翔，不要畫到別人頭上。純品紅色底 `#FF00FF`，沒有地面、沒有影子、沒有文字。入庫前去背。

## 在 Aseprite 做

程式：`C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe`（1.3.18）。批次模式開頭的 `pixellab/handle-pose.lua` `dlg` 錯誤可以略過。

源檔是 `assets/characters/<id>/<id>.aseprite`，兩個標籤：

- `portrait`：一幀，全身立繪
- `head`：一幀，圓形頭。要看得出這個人的臉和髮型

遊戲不讀 `.aseprite`。匯出 cel 的原圖，不要匯出整張畫布：

- 立繪 → `portrait.png`
- 圓頭 → `head.png`（64×64）

圓頭若還沒有、只有立繪，可以用 Aseprite 從立繪裁：

```text
pwsh -File tools/make_head.ps1 -CharacterDir assets/characters/<id>
```

這支腳本會覆寫 `head.png` 和 `<id>.aseprite`。已經在 Aseprite 裡改過的圓頭，不要跑它。

動作跟先發格無關，也不要再為 QB、K、防守各做一套動作圖。舊的 `run/`、`throw/`、`field/` 這類資料夾比賽已不用，不要再補。
