module.exports =
  pkg:
    name: '@makechart/heatmap', version: '0.0.1'
    # lite: 不帶 d3 的 base. 補間走 chart.anim, 可以逐格錄影 ( 見 @plotdb/chart utils/anim )
    extend: {name: "@makechart/base", version: "^0.2.2", path: "lite/index.html"}
    dependencies: []
    i18n:
      "zh-TW":
        "count": "筆數"
        "Mon": "週一", "Tue": "週二", "Wed": "週三", "Thu": "週四", "Fri": "週五", "Sat": "週六", "Sun": "週日"
        "hour": "小時"
        "day": "星期"
        "visits": "造訪數"
  init: ({root, context, t, pubsub}) ->
    pubsub.fire \init, mod: mod {context, t}

svgns = "http://www.w3.org/2000/svg"
mk = (p, tag, cls) ->
  n = document.createElementNS svgns, tag
  if cls => n.setAttribute \class, cls
  p.appendChild n
  n

palettes =
  sequential: {name: "ylorrd", colors: <[#ffffcc #fed976 #fd8d3c #e31a1c #800026]>}
  diverging: {name: "rdbu", colors: <[#2166ac #67a9cf #f7f7f7 #ef8a62 #b2182b]>}

# 給編輯器看的: 格子一律依數值上色, 頂層 palette 沒有作用, 顏色由 heat 的色票決定
pal-inactive = <[diverging sequential]>.map (hm) ->
  when: if hm == \diverging => {cfg: {'heat.mode': \diverging}} else {}
  use: "heat.#hm"
  reason:
    en: "cells are colored by value, so their colors come from heat / #hm; this palette has no effect"
    "zh-TW": "依數值上色，顏色由 heat 的 #hm 色票決定；這組色盤沒有作用"

# ---------------------------------------------------------------- 顏色 ( 與 chinamapadv 的色階相同 )
to-rgb = (c, ldcolor) ->
  c = c.value or c
  if typeof(c) == \string and m = /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.exec c.trim! =>
    h = m.1
    if h.length == 3 => h = h.split('').map(-> it + it).join('')
    return [0 1 2].map (i) -> parseInt h.substr(i * 2, 2), 16
  try
    o = ldcolor.rgb c
    return [o.r, o.g, o.b].map -> Math.round it
  catch e
    return [128, 128, 128]
rgb-str = (c) -> "rgb(#{c.map(-> Math.round(it) >? 0 <? 255).join(',')})"
ramp = (cs) -> (t) ->
  if !(cs and cs.length) => return [200, 200, 200]
  if cs.length == 1 => return cs.0
  t = (if isNaN(t) => 0 else t) >? 0 <? 1
  x = t * (cs.length - 1)
  i = Math.floor(x) <? (cs.length - 2)
  f = x - i
  [0 1 2].map (k) -> cs[i][k] + (cs[i + 1][k] - cs[i][k]) * f
# 給標籤挑黑字或白字
luma = (c) -> (0.299 * c.0 + 0.587 * c.1 + 0.114 * c.2) / 255

# 分位數: 值 -> 名次 ( 0 ~ 1, 相鄰兩值之間線性內插, 相同的值取中間 ), 與反函式. vs 已排序
rank = (vs) -> (x) ->
  n = vs.length
  if n < 2 => return 0.5
  if x <= vs.0 => return 0
  if x >= vs[n - 1] => return 1
  [lo, hi] = [0, n - 1]
  while hi - lo > 1
    m = (lo + hi) .>>. 1
    if vs[m] <= x => lo = m else hi = m
  a = lo
  while a > 0 and vs[a - 1] == vs[lo] => a--
  b = lo
  while b < n - 1 and vs[b + 1] == vs[lo] => b++
  i = if vs[lo] == x => (a + b) / 2 else lo + (x - vs[lo]) / ((vs[lo + 1] - vs[lo]) or 1)
  i / (n - 1)
unrank = (vs) -> (t) ->
  n = vs.length
  if !n => return 0
  if n == 1 => return vs.0
  x = (t >? 0 <? 1) * (n - 1)
  i = Math.floor(x) <? (n - 2) >? 0
  vs[i] + (vs[i + 1] - vs[i]) * (x - i)

# 數值 ( 已排序 ) -> {t: 值 -> 0 ~ 1, color: 0 ~ 1 -> [r,g,b], ...}. 雙極時中點在 0.5
heat = (vs, c, ldcolor) ->
  if !vs.length => return null
  e = c.exponent or 0.5
  tf = switch c.scale
  | \log => (x) -> (if x < 0 => -1 else 1) * Math.log10(1 + Math.abs(x))
  | \pow => (x) -> (if x < 0 => -Math.pow(-x, e) else Math.pow(x, e))
  | \quantile => rank vs
  | otherwise => (x) -> x
  [lo, hi] = [vs.0, vs[* - 1]]
  div = c.mode == \diverging
  cc = c.center or {}
  center = if !div => null
  else if cc.mode == \manual => (cc.value or 0)
  else if cc.mode == \mean => vs.reduce(((a, b) -> a + b), 0) / vs.length
  else
    m = vs.length / 2
    if vs.length % 2 => vs[Math.floor m] else (vs[m - 1] + vs[m]) / 2
  if div and c.symmetric != false =>
    r = Math.max(Math.abs(tf(hi) - tf(center)), Math.abs(tf(center) - tf(lo)))
    [tlo, thi] = [tf(center) - r, tf(center) + r]
  else [tlo, thi] = [tf(lo), tf(hi)]
  tc = if div => tf(center) else null
  steps = Math.round(c.steps or 0)
  t = (v) ->
    x = tf v
    r = if !div => (if thi == tlo => 0.5 else (x - tlo) / (thi - tlo))
    else if x < tc => 0.5 * (x - tlo) / ((tc - tlo) or 1)
    else 0.5 + 0.5 * (x - tc) / ((thi - tc) or 1)
    r = r >? 0 <? 1
    if steps > 1 => r = Math.min(steps - 1, Math.floor(r * steps)) / (steps - 1)
    r
  pal = if div => c.diverging else c.sequential
  cs = ((pal and pal.colors and pal.colors.length and pal.colors) or palettes[if div => \diverging else \sequential].colors)
    .map -> to-rgb it, ldcolor
  inv = switch c.scale
  | \log => (x) -> (if x < 0 => -1 else 1) * (Math.pow(10, Math.abs(x)) - 1)
  | \pow => (x) -> (if x < 0 => -1 else 1) * Math.pow(Math.abs(x), 1 / e)
  | \quantile => unrank vs
  | otherwise => (x) -> x
  {t, color: ramp(cs), div, inv, tlo, thi, tc, steps}

# 同一格有好幾列時的合併方式
aggregate = (vs, how) ->
  if how == \count => return vs.length
  vs = vs.filter -> typeof(it) == \number and isFinite(it)
  if !vs.length => return null
  switch how
  | \mean => vs.reduce(((a, b) -> a + b), 0) / vs.length
  | \min => Math.min.apply Math, vs
  | \max => Math.max.apply Math, vs
  | otherwise => vs.reduce(((a, b) -> a + b), 0)

# 類別的比較: 都是數字時照數字, 否則照字串 ( 中文依筆畫以外的 locale 順序 )
cmp-name = (a, b) ->
  [na, nb] = [+a, +b]
  if "#a" != '' and "#b" != '' and !isNaN(na) and !isNaN(nb) => return na - nb
  "#a".localeCompare "#b"

# 固定種子的亂數 ( mulberry32 ), 範例資料每次都一樣
rand = (seed) -> ->
  seed := (seed + 0x6D2B79F5) .|. 0
  t = seed
  t = Math.imul(t .^. (t .>>>. 15), t .|. 1)
  t = t .^. (t + Math.imul(t .^. (t .>>>. 7), t .|. 61))
  ((t .^. (t .>>>. 14)) .>>>. 0) / 4294967296

mod = ({context, t}) ->
  {chart, ldcolor} = context
  {scale: Scale, format, anim: {join}} = chart.utils

  # 一週每小時的造訪數: 平日白天高、週末晚上高
  sample: ->
    r = rand 7
    days = <[Mon Tue Wed Thu Fri Sat Sun]>
    raw = []
    for d, i in days
      for h from 0 til 24
        weekend = i >= 5
        peak = if weekend => Math.exp(-Math.pow((h - 20) / 3.5, 2)) else Math.exp(-Math.pow((h - 14) / 4, 2))
        base = if h < 6 => 0.08 else 0.25
        o = {}
        o[t \day] = t(d)
        o[t \hour] = "#h"
        o[t \visits] = Math.round(1000 * (base + peak * (if weekend => 0.8 else 1)) * (0.8 + 0.4 * r!))
        raw.push o
    raw: raw
    binding:
      x: {key: t(\hour)}
      y: {key: t(\day)}
      value: {key: t(\visits)}

  # 樣式預設集: 網站先把設定重設成預設值, 再深度合併 config. 所以只寫跟預設不同的部分
  styles:
    * id: \default, name: {en: "Default", "zh-TW": "預設"}, config: {}
    # 依名次分成 5 級, 偏斜的資料也分得開
    * id: \classes, name: {en: "Classes", "zh-TW": "分級"}
      config: heat: {scale: \quantile, steps: 5}
    # 雙極色階, 以中位數為中點
    * id: \diverging, name: {en: "Diverging", "zh-TW": "雙極"}
      config: heat: {mode: \diverging}
    # 每格寫上數值, 格子之間留縫
    * id: \labels, name: {en: "Values", "zh-TW": "標數值"}
      config:
        label: {show: true}
        cell: {gap: 2, radius: 2}
    # 圓點的大小也依數值 ( GitHub 的 punch card )
    * id: \punchcard, name: {en: "Punch card", "zh-TW": "打孔卡"}
      config:
        cell: {shape: \circle, size: \value, gap: 2}
        heat: {empty: \transparent}
  config: ((c) ->
    # 格子本身就是座標, 軸線預設不畫、刻度線短一點 ( false 的預設值會被 konfig 丟掉, 軸那邊沒設定就是不畫 )
    for k in <[xaxis yaxis]>
      c[k].baseline.show.default = false
      c[k].tick.inner.default = 3
    c
  ) chart.utils.config.from({
    preset: \default
    tip: \tip
    xaxis: \axis
    yaxis: \axis
  }) <<< {
    palette: {} <<< chart.utils.config.preset.default.palette <<< {inactive: pal-inactive}
    aggregate: type: \choice, values: <[sum mean count min max]>, default: \sum, desc: {en: "how several rows in the same cell are combined; without a value field, cells count rows", "zh-TW": "同一格有好幾列時如何合併；沒有綁數值時，格子的值是列數"}
    heat:
      mode: type: \choice, values: <[sequential diverging]>, default: \sequential, desc: {en: "sequential: one ramp from low to high; diverging: two colors on either side of a center value", "zh-TW": "sequential：由低到高一條色階；diverging：以中點分成兩側，各用一種顏色"}
      scale: type: \choice, values: <[linear log pow quantile]>, default: \linear, desc: {en: "how values map to colors; quantile uses ranks, so skewed data still spreads over the whole ramp", "zh-TW": "數值對應到顏色的方式；quantile 依名次，偏斜的資料也會用到整條色階"}
      exponent: type: \number, default: 0.5, min: 0.1, max: 5, step: 0.1, desc: {en: "exponent of the pow scale", "zh-TW": "pow 色階的指數"}
      center:
        mode: type: \choice, values: <[median mean manual]>, default: \median, desc: {en: "center of the diverging colors: the median, the mean, or the value below ( manual )", "zh-TW": "雙極色階的中點：中位數、平均，或用下面指定的值 ( manual )"}
        value: type: \number, default: 0, desc: {en: "center value when the center mode is manual", "zh-TW": "中點設為 manual 時的中點數值"}
      symmetric: type: \boolean, default: true, desc: {en: "use the same distance on both sides of the center, so equal shades mean equally far from it", "zh-TW": "中點兩側用相同的距離，同樣深的顏色代表離中點一樣遠"}
      steps: type: \number, default: 0, min: 0, max: 12, step: 1, desc: {en: "number of color classes; 0 keeps the colors continuous", "zh-TW": "色階分成幾級；0 表示連續"}
      sequential: type: \palette, default: palettes.sequential, desc: {en: "colors used in sequential mode", "zh-TW": "sequential 模式用的色票"}
      diverging: type: \palette, default: palettes.diverging, desc: {en: "colors used in diverging mode", "zh-TW": "diverging 模式用的色票"}
      empty: type: \color, default: \#eeeeee, desc: {en: "color of cells without data; transparent leaves them blank", "zh-TW": "沒有資料的格子的顏色；transparent 表示留白"}
    cell:
      shape: type: \choice, values: <[rect circle]>, default: \rect, desc: {en: "shape of the cells", "zh-TW": "格子的形狀"}
      # 圓點的大小: fixed = 填滿格子; value = 面積依數值 ( 絕對值 )
      size: type: \choice, values: <[fixed value]>, default: \fixed, desc: {en: "circle size: fixed fills the cell; value scales the circle area by the value", "zh-TW": "圓點的大小：fixed 填滿格子；value 面積依數值大小"}
      gap: type: \number, default: 1, min: 0, max: 40, step: 0.5, desc: {en: "space between cells ( px )", "zh-TW": "格子之間的間距 ( px )"}
      radius: type: \number, default: 0, min: 0, max: 100, step: 0.5, desc: {en: "corner radius of rectangular cells ( px )", "zh-TW": "方格的圓角半徑 ( px )"}
      square: type: \boolean, default: false, desc: {en: "keep cells square; the grid is centered in the plot area", "zh-TW": "格子維持正方形，整個格網置中"}
    label:
      show: type: \boolean, default: false, desc: {en: "write the values in the cells; labels that don't fit are hidden", "zh-TW": "把數值寫在格子裡；放不下的不顯示"}
      format: type: \format, default: \.3s, desc: {en: "number format of the labels ( d3-format )", "zh-TW": "標籤的數值格式 ( d3-format )"}
      size: type: \number, default: 11, min: 6, max: 48, step: 0.5, desc: {en: "font size of the labels ( px )", "zh-TW": "標籤的字級 ( px )"}
      color:
        type: \color, default: \auto, presets: <[auto]>
        desc: {en: "color of the labels; auto picks black or white to contrast with the cell", "zh-TW": "標籤的顏色；auto 依格子的顏色自動選黑或白"}
        i18n: en: {"auto": "Auto"}, "zh-TW": {"auto": "自動"}
    sort:
      x:
        by: type: \choice, values: <[data name value]>, default: \data, desc: {en: "order of the columns: data keeps the order they first appear, name sorts by name, value by the column total", "zh-TW": "欄的順序：data 照資料中出現的順序，name 依名稱，value 依整欄的總和"}
        dir: type: \choice, values: <[asc desc]>, default: \asc
      y:
        by: type: \choice, values: <[data name value]>, default: \data, desc: {en: "order of the rows: data keeps the order they first appear ( top first ), name sorts by name, value by the row total", "zh-TW": "列的順序：data 照資料中出現的順序 ( 由上而下 )，name 依名稱，value 依整列的總和"}
        dir: type: \choice, values: <[asc desc]>, default: \asc
    legend:
      enabled: type: \boolean, default: true, desc: {en: "show the color scale", "zh-TW": "顯示色條"}
      position: type: \choice, values: <[right bottom]>, default: \right
      format: type: \format, default: \.3s, desc: {en: "number format of the color scale labels", "zh-TW": "色條刻度的數值格式"}
  }
  # 段落 ( tab ) 的說明, key 是段落的路徑. preset 的段落由 chart.utils.config.tabinfo 掛上來, 共用的 common 由核心補
  tabinfo: chart.utils.config.tabinfo({tip: \tip, xaxis: \axis, yaxis: \axis}) <<<
    heat: desc: {en: "the color scale that turns values into cell colors", "zh-TW": "把數值轉成格子顏色的色階"}
    "heat/center": desc: {en: "the center value of the diverging color scale", "zh-TW": "雙極 ( diverging ) 色階的中點"}
    cell: desc: {en: "shape, size and spacing of the cells", "zh-TW": "格子的形狀、大小與間距"}
    label: desc: {en: "values written in the cells", "zh-TW": "寫在格子裡的數值"}
    sort: desc: {en: "the order of the columns and rows", "zh-TW": "欄與列的順序"}
    "sort/x": desc: {en: "the order of the columns", "zh-TW": "欄的順序"}
    "sort/y": desc: {en: "the order of the rows", "zh-TW": "列的順序"}
    legend: desc: {en: "the color scale", "zh-TW": "色條"}
  dimension:
    x: {type: \NCO, name: "column", priority: 1}
    y: {type: \NCO, name: "row", priority: 2}
    value: {type: \R, name: "value", priority: 3}

  init: ->
    @g = Object.fromEntries <[view xaxis yaxis scale]>.map ~> [it, @layout.get-group it]
    @g.cell = mk @g.view, \g, \cells
    @g.label = mk @g.view, \g, \labels
    @g.label.style.pointerEvents = \none
    @scale = {}
    @xaxis = new chart.utils.axis layout: @layout, name: \xaxis, direction: \bottom
    @yaxis = new chart.utils.axis layout: @layout, name: \yaxis, direction: \left
    peek = (d) ~>
      if @xaxis.peek => @xaxis.peek(if d => d.x else null)
      if @yaxis.peek => @yaxis.peek(if d => d.y else null)
    @svg.addEventListener \pointerleave, -> peek null
    @tip = new chart.utils.tip {
      root: @root
      accessor: ({evt}) ~>
        d = evt.target and evt.target.__data__
        if !(d and d.cell) =>
          peek null
          return null
        peek d
        f = format.from(@cfg.tip.format or '.3s')
        b = @binding.value
        name = if b => (b.name or b.key) else t(\count)
        v = if d.v? => "#{f d.v}#{(b or {}).unit or ''}" else '-'
        {group: "#{d.y}", name: "#{d.x}", value: v, value-alt: (if d.n > 1 and b => "#{name} ( #{t \count}: #{d.n} )" else name)}
      range: ~> @layout.get-node \view .getBoundingClientRect!
    }

  destroy: -> @tip.destroy!

  # 點格子對其他圖發 x 與 y 的 filter ( 再點一次取消 )
  filter-dims: -> <[x y]>.filter ~> @binding[it]
  interactions: -> click: @filter-dims!
  filter: (filters, internal) ->

  parse: ->
    how = if @binding.value => (@cfg.aggregate or \sum) else \count
    # 從 raw 重新解析: 核心的 subset 依第一個類別維度對齊 ( 這裡同一個 x 有很多列 ), shrink 也會把值換掉
    group = (rows) ->
      hash = {}
      xs = []
      ys = []
      xh = {}
      yh = {}
      for r in rows
        [x, y] = [r.x, r.y]
        if !(x?) or x == '' or !(y?) or y == '' => continue
        [x, y] = ["#x", "#y"]
        if !xh[x] => xh[x] = true; xs.push x
        if !yh[y] => yh[y] = true; ys.push y
        (hash["#x\u0000#y"] ?= {x, y, vs: [], rows: []})
          ..vs.push r.value
          ..rows.push r._raw
      {hash, xs, ys}
    all = group @_parse-rows(@raw or [])
    sub = if @_subset => group(@_parse-rows @_subset).hash else null
    @xs = all.xs
    @ys = all.ys
    @cells = for k, c of all.hash
      v = aggregate c.vs, how
      d = {key: k, x: c.x, y: c.y, v, n: c.vs.length, cell: true, _raw: c.rows}
      if sub =>
        s = sub[k]
        d.sub = if s => aggregate(s.vs, how) else null
        d.in = !!s
      d

  bind: ->

  resize: ->
    cfg = @cfg
    @root.querySelector('.pdl-layout').classList.toggle \legend-bottom, (cfg.legend.position == \bottom)
    @tip.toggle(if cfg.tip.enabled? => cfg.tip.enabled else true)
    shrink = @_subset and @subset.mode! == \shrink
    @cells.map (d) -> d.cv = if shrink => d.sub else d.v
    vs = @cells.map(-> it.cv).filter(-> it? and isFinite(it)).sort (a, b) -> a - b
    @heat = heat vs, cfg.heat, ldcolor
    # 欄 / 列的順序
    order = (list, dim) ~>
      s = (cfg.sort or {})[dim] or {}
      if !s.by or s.by == \data => return if s.dir == \desc => list.slice!reverse! else list
      tot = {}
      if s.by == \value => @cells.map (d) -> if d.v? => tot[d[dim]] = (tot[d[dim]] or 0) + d.v
      ret = list.slice!sort (a, b) ->
        if s.by == \name => cmp-name(a, b) else ((tot[a] or 0) - (tot[b] or 0)) or cmp-name(a, b)
      if s.dir == \desc => ret.reverse! else ret
    @xorder = order @xs, \x
    @yorder = order @ys, \y
    @scale.x = Scale.band!domain(@xorder).range([0, 1])
    @scale.y = Scale.band!domain(@yorder).range([0, 1])
    cap = (b) -> if !b => '' else (b.name or b.key or '') + (if b.unit => "(#{b.unit})" else '')
    @xaxis.config cfg.xaxis
    @xaxis.scale @scale.x
    @xaxis.caption cap(@binding.x)
    @yaxis.config cfg.yaxis
    @yaxis.scale @scale.y
    @yaxis.caption cap(@binding.y)
    @show-scale = !!(@heat and cfg.legend.enabled != false)
    @layout.get-node \scale .style.display = if @show-scale => '' else \none
    # 兩軸的大小互相影響, 跑兩次. 刻度要在 layout 更新之後給: 軸依自己的寬度決定最多建幾個刻度,
    # 之前是空的圖 ( 寬度 0 ) 的話只會留下第一個
    for i from 0 til 2
      @layout.update false
      # 類別照原字顯示, 不然 0, 1, 2 這種數字會被軸當成數值格式化成 0.00
      @xaxis.ticks @xorder.map -> {v: it, t: it}
      @yaxis.ticks @yorder.map -> {v: it, t: it}
      box = @layout.get-box \view
      [w, h] = [box.width, box.height]
      @offset = [0, 0]
      if cfg.cell.square and @xorder.length and @yorder.length =>
        s = Math.min(w / @xorder.length, h / @yorder.length)
        @offset = [(w - s * @xorder.length) / 2, 0]
        [w, h] = [s * @xorder.length, s * @yorder.length]
      @scale.x.range [@offset.0, @offset.0 + w]
      @scale.y.range [0, h]
      @xaxis.render!
      @yaxis.render!

  render: ->
    {cfg, scale, heat} = @
    tween = (n, attrs, opt = {}) ~> @anim.tween n, attrs, {duration: 350} <<< opt
    bw = scale.x.bandwidth!
    bh = scale.y.bandwidth!
    gap = (cfg.cell.gap or 0) <? (Math.min(bw, bh) / 2)
    [cw, ch] = [(bw - gap) >? 0.5, (bh - gap) >? 0.5]
    empty = cfg.heat.empty or \#eeeeee
    color = (d) ->
      if !(heat and d.cv? and isFinite(d.cv)) => return null
      heat.color heat.t(d.cv)
    # 圓點依數值: 面積正比於絕對值, 最大的填滿格子
    vmax = Math.max.apply(Math, [0] ++ @cells.map(-> Math.abs(it.cv or 0)))
    circle = cfg.cell.shape == \circle
    rmax = Math.min(cw, ch) / 2
    radius = (d) ->
      if cfg.cell.size != \value => return rmax
      if !(d.cv? and vmax) => 0 else Math.sqrt(Math.abs(d.cv) / vmax) * rmax
    # 被選取 / 篩選的程度
    dim = ((cfg.common or {}).subset or {}).opacity ? 0.2
    fx = ((@binding.x or {}).filter or {}).value
    fy = ((@binding.y or {}).filter or {}).value
    op = (d) ~>
      if fx and !(d.x in fx) => return dim
      if fy and !(d.y in fy) => return dim
      if @_subset and @subset.mode! != \shrink and !d.in => return dim
      1
    # 沒有資料的格子也畫 ( 底色 ), 看得出缺值
    keys = {}
    @cells.map -> keys[it.key] = it
    grid = []
    for y in @yorder => for x in @xorder
      k = "#x\u0000#y"
      grid.push(keys[k] or {key: k, x, y, v: null, cv: null, n: 0, cell: true, blank: true})
    pos = (d) -> [scale.x(d.x) + gap / 2, scale.y(d.y) + gap / 2]
    ctx = @
    tag = if circle => \circle else \rect
    if @_tag != tag => @g.cell.textContent = ''; @_tag = tag
    cj = join root: @g.cell, tag: tag, cls: \cell, data: grid, key: (.key)
    cj.exit.map (n) -> tween n, {"style:opacity": 0}, {duration: 200, remove: true}
    cj.update.map (n) ~> @anim.interrupt n
    cj.enter.map (n) ->
      d = n.__data__
      [x, y] = pos d
      if circle =>
        n.setAttribute \cx, x + cw / 2
        n.setAttribute \cy, y + ch / 2
        n.setAttribute \r, 0
      else
        n.setAttribute \x, x
        n.setAttribute \y, y
        n.setAttribute \width, cw
        n.setAttribute \height, ch
      n.style.opacity = 0
      n.style.cursor = \pointer
      n.addEventListener \click, (evt) -> ctx.local.click evt, n.__data__
    cj.nodes.map (n) ->
      d = n.__data__
      [x, y] = pos d
      c = color d
      fill = if c => rgb-str(c) else empty
      attrs = if circle => {cx: x + cw / 2, cy: y + ch / 2, r: (if d.blank or !c => (if cfg.cell.size == \value => 0 else rmax) else radius(d))}
      else {x, y, width: cw, height: ch, rx: (cfg.cell.radius or 0), ry: (cfg.cell.radius or 0)}
      tween n, attrs <<< {fill, "style:opacity": op(d)}
    # 數值標籤
    @g.label.textContent = ''
    if cfg.label.show =>
      f = format.from(cfg.label.format or '.3s')
      size = cfg.label.size or 11
      lc = cfg.label.color
      auto = !lc or lc in <[auto transparent]>
      for d in grid
        if !(d.cv? and isFinite(d.cv)) => continue
        txt = f d.cv
        # 字寬約略估: 半形 0.6em
        if txt.length * size * 0.6 > cw - 2 or size > ch - 1 => continue
        [x, y] = pos d
        n = mk @g.label, \text
        n.textContent = txt
        c = color d
        n.setAttribute \x, x + cw / 2
        n.setAttribute \y, y + ch / 2
        n.setAttribute \text-anchor, \middle
        n.setAttribute \dominant-baseline, \central
        n.setAttribute \font-size, size
        n.setAttribute \fill, (if !auto => lc else if c and luma(c) < 0.55 => \#fff else \#000)
        n.style.opacity = op d
    @local.draw-scale!

  local:
    click: (evt, d) ->
      if !(@binding.x or @binding.y) => return
      fx = ((@binding.x or {}).filter or {}).value
      fy = ((@binding.y or {}).filter or {}).value
      same = fx and fy and fx.length == 1 and fy.length == 1 and fx.0 == d.x and fy.0 == d.y
      filters = {}
      if @binding.x => filters.x = if same => undefined else {type: \index, value: [d.x]}
      if @binding.y => filters.y = if same => undefined else {type: \index, value: [d.y]}
      @filter filters, true

    # 色條 ( 連續 / 分級; 雙極時標出中點 )
    draw-scale: ->
      g = @g.scale
      g.textContent = ''
      s = @heat
      if !(@show-scale and s) => return
      box = @layout.get-box \scale
      bottom = @cfg.legend.position == \bottom
      f = format.from(@cfg.legend.format or '.3s')
      unit = (@binding.value or {}).unit or ''
      id = "heatmap-grad-#{Math.random!toString(36).substring(2)}"
      grad = mk mk(g, \defs), \linearGradient
      grad.setAttribute \id, id
      if bottom => grad.setAttribute \x2, '100%'
      else
        grad.setAttribute \x2, '0'
        grad.setAttribute \y1, '100%'
        grad.setAttribute \y2, '0'
      steps = s.steps
      n = if steps > 1 => steps else 24
      for i from 0 til n
        for e in (if steps > 1 => [i / n, (i + 1) / n] else [i / (n - 1)])
          st = mk grad, \stop
          st.setAttribute \offset, "#{(e * 100).toFixed(2)}%"
          st.setAttribute \stop-color, rgb-str(s.color(if steps > 1 => i / (steps - 1) else i / (n - 1)))
      th = 10
      len = (if bottom => box.width - 20 else box.height - 30) >? 20
      rect = mk g, \rect
      rect.setAttribute \fill, "url(##id)"
      [rx, ry, rw, rh] = if bottom => [10, 0, len, th] else [0, 10, th, len]
      for k, v of {x: rx, y: ry, width: rw, height: rh} => rect.setAttribute k, v
      val = (t) ->
        x = if !s.div => s.tlo + (s.thi - s.tlo) * t
        else if t < 0.5 => s.tlo + (s.tc - s.tlo) * t * 2
        else s.tc + (s.thi - s.tc) * (t - 0.5) * 2
        s.inv x
      for t in [0 0.5 1]
        n = mk g, \text
        n.textContent = "#{f val(t)}#{if t == 1 => unit else ''}"
        n.setAttribute \font-size, '0.75em'
        n.setAttribute \fill, \currentColor
        if bottom =>
          n.setAttribute \x, 10 + len * t
          n.setAttribute \y, th + 14
          n.setAttribute \text-anchor, \middle
        else
          n.setAttribute \x, th + 4
          n.setAttribute \y, 10 + len * (1 - t)
          n.setAttribute \dominant-baseline, \central
