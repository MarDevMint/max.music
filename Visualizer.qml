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
  }

  FrameAnimation {
    id: frameDriver
    running: viz.visible && (viz.live || viz.energy > 0.004 || viz.jump > 0.001)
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
      ctx.lineWidth = 1
      ctx.strokeStyle = soft
      ctx.beginPath()
      for (var x3 = 0; x3 <= w; x3 += 2) {
        var y3 = mid - levelAt(x3 / w) * H * 0.45
        if (x3 === 0) ctx.moveTo(x3, y3); else ctx.lineTo(x3, y3)
      }
      ctx.stroke()
    } else if (mode === "mirror") {
      // Filled symmetric spectrum (top + bottom), smooth outline.
      ctx.fillStyle = Qt.rgba(main.r, main.g, main.b, 0.85)
      ctx.beginPath()
      ctx.moveTo(0, mid)
      for (var x4 = 0; x4 <= w; x4 += 2) ctx.lineTo(x4, mid - (0.5 + levelAt(x4 / w) * H * 0.48))
      for (var x5 = w; x5 >= 0; x5 -= 2) ctx.lineTo(x5, mid + (0.5 + levelAt(x5 / w) * H * 0.48))
      ctx.closePath()
      ctx.fill()
    }
  }
}
