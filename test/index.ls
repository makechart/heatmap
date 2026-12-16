# heatmap 的 test case ( @makechart/viewer 的 mctest )
# 每份資料用自己的種子, 跟產生的先後順序無關

# 一週每小時: 欄 = 時, 列 = 星期
week = (seed = 1) ->
  rnd = mctest.random seed
  raw = []
  for d in <[Mon Tue Wed Thu Fri Sat Sun]>
    for h from 0 til 24 => raw.push {day: d, hour: h, v: Math.round(rnd! * 1000)}
  raw: raw, binding: {x: {key: \hour}, y: {key: \day}, value: {key: \v, unit: \次}}

# 相關係數矩陣 ( -1 ~ 1 ), 對角線是 1
corr = (n = 6, seed = 2) ->
  rnd = mctest.random seed
  ks = [0 til n].map -> "V#it"
  m = {}
  raw = []
  for a, i in ks
    for b, j in ks
      v = if i == j => 1 else if j < i => m["#b:#a"] else Math.round((rnd! * 2 - 1) * 100) / 100
      m["#a:#b"] = v
      raw.push {a, b, v}
  raw: raw, binding: {x: {key: \a}, y: {key: \b}, value: {key: \v}}

# 原始列 ( 同一格好幾列 ), 缺一些格子
records = (n = 200, seed = 3) ->
  rnd = mctest.random seed
  raw: [0 til n].map ->
    {cat: "C#{Math.floor(rnd! * 5)}", grp: "G#{Math.floor(Math.pow(rnd!, 2) * 6)}", amt: Math.round(rnd! * 100)}
  binding: {x: {key: \cat}, y: {key: \grp}, value: {key: \amt}}

mctest.suite do
  size: [560, 360]
  normalize: [[/heatmap-grad-[a-z0-9]+/g, "heatmap-grad-x"]]
  data:
    week: week!
    corr: corr!
    records: records!
    count: -> d = records!; delete d.binding.value; d
  cases:
    * name: "week", data: \week
    * name: "corr", data: \corr
    * name: "corr:diverging", data: \corr, config: {heat: {mode: \diverging, center: {mode: \manual, value: 0}}, label: {show: true, format: '.2f'}, cell: {square: true}}
    * name: "records:sum", data: \records
    * name: "records:mean", data: \records, config: {aggregate: \mean}
    * name: "count", data: \count
    * name: "classes", data: \week, config: {heat: {scale: \quantile, steps: 5}}
    * name: "legend:bottom", data: \week, config: {legend: {position: \bottom}}
    * name: "legend:off", data: \week, config: {legend: {enabled: false}}
    * name: "labels", data: \records, config: {label: {show: true}, cell: {gap: 2, radius: 3}}
    * name: "punchcard", data: \week, config: {cell: {shape: \circle, size: \value, gap: 2}, heat: {empty: \transparent}}
    * name: "sort:name-desc", data: \records, config: {sort: {x: {by: \name, dir: \desc}, y: {by: \value, dir: \desc}}}
    * name: "small", data: \week, size: [300, 200]
    # 圖表自己的範例資料 ( 說明卡與樣式縮圖用 )
    * name: "sample", data: (-> {raw: [], binding: {}}), steps: (c) -> d = c.mod.sample!; c.set-raw d.raw, d.binding
    * name: "empty", data: -> {raw: [], binding: {x: {key: \a}, y: {key: \b}, value: {key: \v}}}
    * name: "update", data: \records, steps: (c) -> d = records 80, 9; c.set-raw d.raw, d.binding
    # 點一格: x 與 y 都篩選, 其他格子變淡
    * name: "click", data: \records
      steps:
        * (c, ctx) -> ctx.root.querySelectorAll('.cell')[7].dispatchEvent new MouseEvent(\click, {bubbles: true})
        * (c, ctx) -> ctx.wait 450
