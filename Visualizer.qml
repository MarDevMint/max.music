import QtQuick

// Cava-driven canvas. Effects ported from Music Flow
// (Clifford-Baidoo/Omarchy-music-flow, MIT), re-driven by real frequency
// bands + beatjump. See CREDITS.md.
//
// CPU notes:
//  * paints only while `live` (something audible) or while decaying;
//  * paint rate is capped at `fpsCap` (30 eco / 60 smooth) regardless of the
//    display refresh rate;
//  * when idle it draws one flat frame and stops completely.
Canvas {
  id: viz

  property var service: null
  property string mode: "wave"
  property color main: "white"
  property color fg: "white"
  property int fpsCap: 30
  property bool live: false

  renderStrategy: Canvas.Cooperative
  renderTarget: Canvas.FramebufferObject

  // Smoothed copy of cava bands, eased toward each new frame.
  property var disp: []
  property real energy: 0
  property real bass: 0
  property real phase: 0
  property real acc: 0
  property real clock: 0
  // Beat shockwaves for aurora/neon: [{ t: age seconds, s: strength }]
  property var ripples: []

  // Beatjump: 0..1 kick, snapped up on a hit, falls back with a bounce.
  property real jump: 0
  onJumpChanged: if (!frameDriver.running) requestPaint()
  SequentialAnimation {
    id: jumpAnim
    property real strength: 1
    NumberAnimation { target: viz; property: "jump"; to: jumpAnim.strength; duration: 60; easing.type: Easing.OutQuad }
    NumberAnimation { target: viz; property: "jump"; to: 0; duration: 460; easing.type: Easing.OutBounce }
  }
  Connections {
    target: viz.service
    function onBeat(strength) {
      if (!viz.live || !viz.visible) return
      jumpAnim.strength = strength
      jumpAnim.restart()
      if (viz.mode === "aurora" || viz.mode === "neon") {
        var r = viz.ripples.slice(-3)
        r.push({ t: 0, s: strength })
        viz.ripples = r
      }
    }
  }

  onModeChanged: requestPaint()
  onMainChanged: requestPaint()

  function band(i) {
    if (!disp.length) return 0
    return disp[Math.max(0, Math.min(disp.length - 1, i))]
  }

  // Level at horizontal fraction f (0..1), mirrored: bass in the middle,
  // treble fanning out to both edges.
  function levelAt(f) {
    var n = disp.length
    if (!n) return 0
    var m = Math.abs(f - 0.5) * 2 * (n - 1)
    var a = Math.floor(m)
    var t = m - a
    return band(a) * (1 - t) + band(a + 1) * t
  }

  function step(dt) {
    var src = service && service.levels ? service.levels : []
    var n = Math.max(src.length, disp.length, 1)
    var next = []
    var sum = 0
    var bsum = 0
    var k = Math.min(1, dt * 18)
    for (var i = 0; i < n; i++) {
      // Perceptual curve lifts quiet bands so motion reads at bar size.
      var target = i < src.length ? Math.pow(src[i], 0.6) : 0
      var cur = i < disp.length ? disp[i] : 0
      var v = cur + (target - cur) * k
      next.push(v)
      sum += v
      if (i < 4) bsum += v
    }
    disp = next
    energy = sum / n
    bass = bsum / Math.min(4, n)
    phase = (phase + dt * Math.PI * 2 / 2.2 * (0.4 + energy * 2.2)) % (Math.PI * 2)
    clock = (clock + dt) % 1000
    if (ripples.length) {
      var alive = []
      for (var r = 0; r < ripples.length; r++) {
        var age = ripples[r].t + dt
        if (age < 0.7) alive.push({ t: age, s: ripples[r].s })
      }
      ripples = alive
    }
  }

  // Average of a band range (0..1 indices fraction), for aurora layers.
  function rangeLevel(from, to) {
    var n = disp.length
    if (!n) return 0
    var a = Math.floor(from * n), b = Math.max(a + 1, Math.floor(to * n))
    var sum = 0
    for (var i = a; i < b && i < n; i++) sum += disp[i]
    return sum / Math.max(1, Math.min(b, n) - a)
  }

  FrameAnimation {
    id: frameDriver
    running: viz.visible && (viz.live || viz.energy > 0.004 || viz.jump > 0.001 || viz.ripples.length > 0)
    onTriggered: {
      if (frameTime <= 0 || frameTime > 0.5) return
      viz.acc += frameTime
      var minDt = 1 / Math.max(10, viz.fpsCap)
      if (viz.acc + 0.002 < minDt) return
      viz.step(viz.acc)
      viz.acc = 0
      viz.requestPaint()
    }
    onRunningChanged: if (!running) { viz.acc = 0; viz.requestPaint() }
  }

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    var w = width, h = height
    if (w <= 0 || h <= 0) return
    var J = jump
    var mid = h / 2 - J * h * 0.16
    var H = h * 0.7 * (1 + 0.8 * J)
    var e = energy
    var main = e > 0.08 || live ? viz.main : Qt.rgba(viz.main.r, viz.main.g, viz.main.b, 0.45)
    var soft = Qt.rgba(viz.fg.r, viz.fg.g, viz.fg.b, 0.75)

    if (mode === "wave") {
      ctx.lineWidth = 1.3 + bass * 1.2 + J * 1.4
      ctx.strokeStyle = main
      ctx.beginPath()
      for (var x = 0; x <= w; x += 2) {
        var f = x / w
        var amp = H * 0.06 + H * 0.44 * levelAt(f)
        var kk = f * Math.PI * 4
        var y = mid + Math.sin(kk + phase) * Math.cos(kk * 0.5 + phase * 0.6) * amp
        if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
      }
      ctx.stroke()
      if (e > 0.05) {
        ctx.lineWidth = 0.9
        ctx.strokeStyle = soft
        ctx.beginPath()
        for (var x2 = 0; x2 <= w; x2 += 2) {
          var f2 = x2 / w
          var y2 = mid + Math.sin(f2 * Math.PI * 3 - phase * 1.2) * (H * 0.32 * levelAt(1 - f2))
          if (x2 === 0) ctx.moveTo(x2, y2); else ctx.lineTo(x2, y2)
        }
        ctx.stroke()
      }
    } else if (mode === "bars") {
      var nb = Math.max(8, Math.round(w / 5))
      var slot = w / nb
      var bw = Math.max(1.5, slot * 0.5)
      ctx.fillStyle = main
      for (var b = 0; b < nb; b++) {
        var lv = levelAt((b + 0.5) / nb)
        var bh = Math.max(2, lv * H)
        var r = Math.min(bw / 2, bh / 2)
        ctx.beginPath()
        ctx.roundedRect(b * slot + (slot - bw) / 2, mid - bh / 2, bw, bh, r, r)
        ctx.fill()
      }
    } else if (mode === "dots") {
      var nd = Math.max(6, Math.round(w / 6))
      var stepX = w / (nd + 1)
      ctx.fillStyle = main
      for (var d = 1; d <= nd; d++) {
        var lvd = levelAt(d / (nd + 1))
        var dy = mid + Math.sin(phase * 2 + d * 0.6) * (H * 0.08 + H * 0.38 * lvd)
        ctx.beginPath()
        ctx.arc(d * stepX, dy, 1.3 + lvd * 1.8 + bass * 0.8 + J * 1.5, 0, Math.PI * 2)
        ctx.fill()
      }
    } else if (mode === "particles") {
      var np = Math.max(8, Math.round(w / 5))
      for (var p = 0; p < np; p++) {
        var px = (p * (w / np) + (phase / (Math.PI * 2)) * w * (0.6 + e)) % w
        var lvp = levelAt(px / w)
        var py = mid + Math.sin(px * 0.09 + phase + p) * (H * 0.06 + H * 0.4 * lvp)
        ctx.fillStyle = p % 2 === 0 ? main : soft
        ctx.beginPath()
        ctx.arc(px, py, 1.2 + lvp * 1.4 + bass * 0.8 + J * 1.4, 0, Math.PI * 2)
        ctx.fill()
      }
    } else if (mode === "pulse") {
      var radius = Math.max(2, (w / 2) * (0.2 + bass * 0.75 + J * 0.35))
      var grad = ctx.createRadialGradient(w / 2, mid, 1, w / 2, mid, radius)
      grad.addColorStop(0, main)
      grad.addColorStop(1, "transparent")
      ctx.fillStyle = grad
      ctx.fillRect(0, 0, w, h)
    } else if (mode === "mirror") {
      // Filled symmetric spectrum (top + bottom), smooth outline.
      ctx.fillStyle = Qt.rgba(main.r, main.g, main.b, 0.85)
      ctx.beginPath()
      ctx.moveTo(0, mid)
      for (var x4 = 0; x4 <= w; x4 += 2) ctx.lineTo(x4, mid - (0.5 + levelAt(x4 / w) * H * 0.48))
      for (var x5 = w; x5 >= 0; x5 -= 2) ctx.lineTo(x5, mid + (0.5 + levelAt(x5 / w) * H * 0.48))
      ctx.closePath()
      ctx.fill()
    } else if (mode === "aurora") {
      // Three translucent curtains: bass (slow, wide), mids, highs (fast,
      // thin). Each is a filled ribbon with a vertical gradient that fades to
      // nothing, so overlaps glow. Shockwaves ripple out from the centre on
      // every beat, and treble crests throw off sparkles.
      var layers = [
        { lv: rangeLevel(0, 0.2), k: 1.6, sp: 0.6, amp: 0.55, a: 0.55, off: 0 },
        { lv: rangeLevel(0.2, 0.55), k: 2.6, sp: -1.1, amp: 0.42, a: 0.40, off: 2.1 },
        { lv: rangeLevel(0.55, 1), k: 4.2, sp: 1.9, amp: 0.30, a: 0.32, off: 4.2 }
      ]
      for (var L = 0; L < layers.length; L++) {
        var ly = layers[L]
        var lift = Math.pow(ly.lv, 0.7)
        var g = ctx.createLinearGradient(0, mid - H * 0.6, 0, mid + H * 0.6)
        g.addColorStop(0, Qt.rgba(main.r, main.g, main.b, 0))
        g.addColorStop(0.45, Qt.rgba(main.r, main.g, main.b, ly.a * (0.5 + lift * 0.5) + J * 0.2))
        g.addColorStop(0.55, Qt.rgba(main.r, main.g, main.b, ly.a * (0.5 + lift * 0.5) + J * 0.2))
        g.addColorStop(1, Qt.rgba(main.r, main.g, main.b, 0))
        ctx.fillStyle = g
        ctx.beginPath()
        var top = []
        for (var xa = 0; xa <= w; xa += 3) {
          var fa = xa / w
          // Taper at the edges so the curtain floats instead of being cut.
          var taper = Math.sin(fa * Math.PI)
          var wav = Math.sin(fa * Math.PI * ly.k + clock * ly.sp * 3 + ly.off)
            * Math.cos(fa * Math.PI * 1.3 - clock * ly.sp)
          var thick = (H * 0.06 + H * ly.amp * (0.25 + lift) * levelAt(fa)) * taper + 0.6
          var cy = mid + wav * H * 0.22 * (0.3 + lift) * taper
          top.push({ x: xa, y: cy - thick, b: cy + thick })
          if (xa === 0) ctx.moveTo(xa, cy - thick); else ctx.lineTo(xa, cy - thick)
        }
        for (var q = top.length - 1; q >= 0; q--) ctx.lineTo(top[q].x, top[q].b)
        ctx.closePath()
        ctx.fill()
        // Sparkles on the highs layer crests.
        if (L === 2 && ly.lv > 0.25) {
          ctx.fillStyle = Qt.rgba(viz.fg.r, viz.fg.g, viz.fg.b, Math.min(0.9, ly.lv))
          for (var sp = 0; sp < top.length; sp += 5) {
            var tw = Math.sin(clock * 9 + sp * 1.7)
            if (tw < 0.55) continue
            ctx.beginPath()
            ctx.arc(top[sp].x, top[sp].y, 0.6 + tw * ly.lv * 1.4, 0, Math.PI * 2)
            ctx.fill()
          }
        }
      }
      // Beat shockwaves: flattened rings expanding from the centre.
      for (var ri = 0; ri < ripples.length; ri++) {
        var rp = ripples[ri]
        var prog = rp.t / 0.7
        var rw = w * (0.08 + prog * 0.55)
        var rh = h * (0.15 + prog * 0.35)
        ctx.lineWidth = 1.4 * (1 - prog) + 0.3
        ctx.strokeStyle = Qt.rgba(main.r, main.g, main.b, (1 - prog) * 0.8 * rp.s)
        ctx.beginPath()
        ctx.ellipse(w / 2 - rw / 2, h / 2 - rh / 2, rw, rh)
        ctx.stroke()
      }
    } else if (mode === "neon") {
      // A neon tube: the spectrum line drawn as stacked strokes, wide and
      // faint to thin and bright, so it glows. Beats overdrive the glow and
      // send a flash travelling along the tube.
      var pts = []
      for (var xn = 0; xn <= w; xn += 2) {
        var fn = xn / w
        var tn = Math.sin(fn * Math.PI)
        var yn = mid + Math.sin(fn * Math.PI * 3 + phase) * H * 0.36 * levelAt(fn) * tn
          - Math.sin(fn * Math.PI * 7 - phase * 1.5) * H * 0.08 * levelAt(1 - fn) * tn
        pts.push(xn, yn)
      }
      var glow = 0.35 + energy * 0.5 + J * 0.6
      var passes = [ [7, 0.06], [4.5, 0.12], [2.6, 0.28], [1.2, 1] ]
      for (var pi2 = 0; pi2 < passes.length; pi2++) {
        var last = pi2 === passes.length - 1
        ctx.lineWidth = passes[pi2][0] * (1 + J * 0.5)
        ctx.lineCap = "round"
        ctx.lineJoin = "round"
        ctx.strokeStyle = last ? Qt.rgba(viz.fg.r * 0.3 + main.r * 0.7, viz.fg.g * 0.3 + main.g * 0.7, viz.fg.b * 0.3 + main.b * 0.7, 1)
                               : Qt.rgba(main.r, main.g, main.b, Math.min(1, passes[pi2][1] * glow * 2))
        ctx.beginPath()
        for (var pn = 0; pn < pts.length; pn += 2) {
          if (pn === 0) ctx.moveTo(pts[pn], pts[pn + 1]); else ctx.lineTo(pts[pn], pts[pn + 1])
        }
        ctx.stroke()
      }
      // Beat flash running outward from the centre along the tube.
      for (var rn = 0; rn < ripples.length; rn++) {
        var pr = ripples[rn].t / 0.7
        var dx = pr * w / 2
        var fa2 = (1 - pr) * ripples[rn].s
        ctx.fillStyle = Qt.rgba(main.r, main.g, main.b, fa2)
        var ix = Math.min(pts.length / 2 - 1, Math.round((w / 2 + dx) / 2))
        var ix2 = Math.max(0, Math.round((w / 2 - dx) / 2))
        ctx.beginPath(); ctx.arc(pts[ix * 2], pts[ix * 2 + 1], 2.2 * fa2 + 0.5, 0, Math.PI * 2); ctx.fill()
        ctx.beginPath(); ctx.arc(pts[ix2 * 2], pts[ix2 * 2 + 1], 2.2 * fa2 + 0.5, 0, Math.PI * 2); ctx.fill()
      }
    }
  }
}
