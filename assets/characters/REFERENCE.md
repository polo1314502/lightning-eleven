# 球員圖像參考

每個角色遊戲裡只讀兩張圖。立繪是每人原本的一張全身圖。頭身共用、五款身體那套已停用，肩膀和脖子接不穩。場上不要做跑、傳、接、擋、倒地，也不要生成動作影片。

| 圖 | 檔案 | 用在哪 |
| --- | --- | --- |
| 立繪 | `portrait.png` | 名冊、訓練、招募、先發。全身，朝右 |
| 圓頭 | `head.png` | 比賽。64×64，圓形，圓外透明。場上畫成直徑 32 的小頭 |

沒有 `head.png` 的人，比賽裡仍是色塊圓。

風格以閃光翔為準：16-bit 像素，粗黑邊，大眼睛。初代閃電十一人那種運動員。閃電紋只屬於閃光翔。沒有地面、沒有影子、沒有文字。球衣號碼留在各人自己的立繪上。

## 怎麼重做

不要跑 `tools/compose_look.ps1`，也不要跑 `python tools/look_compose.py --write`。那兩支會用五款共用身體蓋掉立繪。

程式：`C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe`（1.3.18）。

只重裁一個人的圓頭：

```text
pwsh -File tools/make_head.ps1 -CharacterDir assets/characters/<id>
```

已經在 Aseprite 裡改過的圓頭，不要跑它。遊戲讀 PNG，不讀 `.aseprite`。標籤是 `portrait`、`head`。

舊的 `run/`、`throw/`、`field/` 比賽已不用，不要再補。必殺技以後用共用的效果圖，不要為每個人各做一套。
