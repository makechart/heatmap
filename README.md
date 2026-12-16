# @makechart/heatmap

矩陣熱力圖: 欄 ( `x` ) × 列 ( `y` ) 的每一格依數值上色. 色階、色條與 chinamapadv 的 `heat` 相同.


## 資料

| 維度 | 型別 | 說明 |
| --- | --- | --- |
| `x` | NCO | 欄 |
| `y` | NCO | 列 |
| `value` | R | 格子的值. 沒綁時是該格的列數 |

同一格有好幾列時依 `aggregate` 合併 ( `sum` / `mean` / `count` / `min` / `max`, 預設 `sum` ). 沒有資料的格子畫成 `heat.empty` 的顏色.


## 設定

 - `heat`: 色階. `mode` 是 `sequential` ( 由低到高 ) 或 `diverging` ( 以中點分兩側 ); `scale` 是 `linear` / `log` / `pow` / `quantile` ( 依名次 ); `steps` 大於 1 時分級
 - `cell`: `shape` ( `rect` / `circle` ), `size` ( 圓點的面積依數值: `value` ), `gap`, `radius`, `square` ( 維持正方形 )
 - `label`: 把數值寫在格子裡 ( 放不下的不寫 ), 字色 `auto` 依底色選黑或白
 - `sort.x` / `sort.y`: 欄 / 列的順序. `data` ( 出現的順序 ) / `name` / `value` ( 整欄 / 整列的總和 )
 - `xaxis` / `yaxis`: 同其他圖的軸, 只是軸線預設不畫
 - `legend`: 色條, 右邊或下方

點一格會對其他圖發 `x` 與 `y` 的 filter ( 再點一次取消 ), 其他格子變淡.


## 開發

    npm run build      # src/index.pug -> dist/index.html
    npm test           # mctest, 跟 test/snapshot 比對
    npm run test:serve # 開 UI 看圖
