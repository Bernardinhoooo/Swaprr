// Builds "Swaprr Launch Film.aep" from the PNGs in assets/ (made by make-assets.swift)
// and the soundtrack in audio/ (made by make-audio.py).
// Run inside After Effects: File › Scripts › Run Script File…
//
// 1920 × 1080, 30 fps, 34 s. Light Apple-style film:
//   0–3.5   icon + wordmark
//   3.8–8   "Convert any image." / "Without losing quality."
//   8–19.3  the app window: drop files, pick JPEG, converted, saved
//   19.5–24 the 11 formats
//   24.5–29 Lossless. Private. Free.
//   29–34   end card

var ROOT = (function () {
    var here = new File($.fileName).parent;
    return here.fsName + "/";
})();
var A = ROOT + "assets/";
var LOG = [];
function log(s) { LOG.push(String(s)); }

var FPS = 30, DUR = 34;
function rgb(h) { return [(h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255]; }
var BG = rgb(0xF5F5F7), INK = rgb(0x1D1D1F), GREY = rgb(0x6E6E73), BLUE = rgb(0x0071E3), WHITE = [1, 1, 1];
var F_SEMI = "InterTight-SemiBold", F_MED = "InterTight-Medium", F_REG = "InterTight-Regular";

// ---------------------------------------------------------------- keyframes

function easeArr(prop, inf) {
    var t = prop.propertyValueType, n = 1;
    if (t !== PropertyValueType.TwoD_SPATIAL && t !== PropertyValueType.ThreeD_SPATIAL && prop.value instanceof Array) n = prop.value.length;
    var a = [];
    for (var i = 0; i < n; i++) a.push(new KeyframeEase(0, inf));
    return a;
}

/** keys: [[time, value], …]. outInf shapes how a move starts, inInf how it settles. */
function anim(prop, keys, inInf, outInf) {
    if (inInf === undefined) inInf = 88;
    if (outInf === undefined) outInf = 25;
    var i;
    for (i = 0; i < keys.length; i++) prop.setValueAtTime(keys[i][0], keys[i][1]);
    for (i = 0; i < keys.length; i++) {
        var idx = prop.nearestKeyIndex(keys[i][0]);
        prop.setTemporalEaseAtKey(idx, easeArr(prop, inInf), easeArr(prop, outInf));
    }
}

function hold(prop, keys) {
    for (var i = 0; i < keys.length; i++) {
        prop.setValueAtTime(keys[i][0], keys[i][1]);
        var idx = prop.nearestKeyIndex(keys[i][0]);
        prop.setInterpolationTypeAtKey(idx, KeyframeInterpolationType.HOLD, KeyframeInterpolationType.HOLD);
    }
}

function blurOf(l) {
    var fx = l.property("ADBE Effect Parade");
    var b = fx.property("ADBE Gaussian Blur 2");
    if (!b) b = fx.addProperty("ADBE Gaussian Blur 2");
    return b.property(1);
}

/** Fade + rise + unblur, the film's one entrance. */
function reveal(l, t, o) {
    o = o || {};
    var d = o.d || 0.9, dy = o.dy === undefined ? 30 : o.dy, bl = o.blur === undefined ? 18 : o.blur;
    var p = l.transform.position.value;
    anim(l.transform.opacity, [[t, 0], [t + d * 0.55, 100]], 70, 30);
    if (dy) anim(l.transform.position, [[t, [p[0], p[1] + dy]], [t + d, p]], 92, 18);
    if (bl) anim(blurOf(l), [[t, bl], [t + d * 0.75, 0]], 80, 20);
}

/** The matching exit: fade, drift up, blur. */
function conceal(l, t, o) {
    o = o || {};
    var d = o.d || 0.5, dy = o.dy === undefined ? -16 : o.dy, bl = o.blur === undefined ? 14 : o.blur;
    var p = l.transform.position.valueAtTime(t, false);
    anim(l.transform.opacity, [[t, 100], [t + d, 0]], 40, 60);
    if (dy) anim(l.transform.position, [[t, p], [t + d, [p[0], p[1] + dy]]], 30, 70);
    if (bl) anim(blurOf(l), [[t, 0], [t + d, bl]], 30, 70);
    l.outPoint = t + d + 0.05;
}

// ---------------------------------------------------------------- layers

function text(comp, s, size, fontName, color, pos, tracking) {
    var l = comp.layers.addText(s);
    var p = l.property("ADBE Text Properties").property("ADBE Text Document");
    var d = p.value;
    d.resetCharStyle();
    d.font = fontName;
    d.fontSize = size;
    d.applyFill = true;
    d.fillColor = color;
    d.applyStroke = false;
    d.tracking = tracking || 0;
    d.justification = ParagraphJustification.CENTER_JUSTIFY;
    p.setValue(d);
    l.transform.position.setValue(pos);
    return l;
}

function roundedRect(comp, name, w, h, radius, fill, strokeOpacity) {
    var s = comp.layers.addShape();
    s.name = name;
    var g = s.property("ADBE Root Vectors Group").addProperty("ADBE Vector Group");
    var v = g.property("ADBE Vectors Group");
    var r = v.addProperty("ADBE Vector Shape - Rect");
    r.property("ADBE Vector Rect Size").setValue([w, h]);
    r.property("ADBE Vector Rect Roundness").setValue(radius);
    if (strokeOpacity) {
        var st = v.addProperty("ADBE Vector Graphic - Stroke");
        st.property("ADBE Vector Stroke Color").setValue([0, 0, 0]);
        st.property("ADBE Vector Stroke Width").setValue(1.5);
        st.property("ADBE Vector Stroke Opacity").setValue(strokeOpacity);
    }
    var f = v.addProperty("ADBE Vector Graphic - Fill");
    f.property("ADBE Vector Fill Color").setValue(fill);
    return s;
}

function softShadow(l, opacity, distance, softness) {
    var ds = l.property("ADBE Effect Parade").addProperty("ADBE Drop Shadow");
    var op = ds.property(2);
    op.setValue((op.hasMax ? op.maxValue : 255) * opacity);
    ds.property(3).setValue(180);
    ds.property(4).setValue(distance);
    ds.property(5).setValue(softness);
}

// ---------------------------------------------------------------- build

function build() {
    app.project.close(CloseOptions.DO_NOT_SAVE_CHANGES);
    var proj = app.newProject();
    proj.bitsPerChannel = 8;

    var fAssets = proj.items.addFolder("Assets");
    var fComps = proj.items.addFolder("Precomps");
    var items = {};
    function img(name) {
        if (!items[name]) {
            var f = new File(A + name + ".png");
            if (!f.exists) throw new Error("missing asset " + name);
            items[name] = proj.importFile(new ImportOptions(f));
            items[name].parentFolder = fAssets;
        }
        return items[name];
    }

    var main = proj.items.addComp("Swaprr — Launch Film", 1920, 1080, 1, DUR, FPS);
    main.bgColor = BG;
    main.motionBlur = true;
    main.shutterAngle = 180;

    // ============================================================ the window
    var win = proj.items.addComp("App Window", 1920, 1080, 1, DUR, FPS);
    win.parentFolder = fComps;
    win.bgColor = BG;
    win.motionBlur = true;

    // Window assets share one canvas: window (760 × 440 pt) + 60 pt margin, at 3.5 px/pt.
    // Shown at 50 % → 1.75 px/pt, window's top-left at (295, 240) in the comp.
    var OX = 295, OY = 240, S = 1.75, M = 60, K = 3.5;
    function wp(x, y) { return [OX + S * x, OY + S * y]; }
    function wl(name) {
        var l = win.layers.add(img(name));
        l.name = name;
        l.transform.scale.setValue([50, 50]);
        l.transform.position.setValue([960, 625]);
        return l;
    }
    function anchorAt(l, x, y) {          // pivot a window asset around a window point
        l.transform.anchorPoint.setValue([(x + M) * K, (y + M) * K]);
        l.transform.position.setValue(wp(x, y));
    }
    function fade(l, keys) { anim(l.transform.opacity, keys, 60, 40); }
    function slideIn(l, t) {
        var p = l.transform.position.value;
        anim(l.transform.position, [[t, [p[0] - 16, p[1]]], [t + 0.5, p]], 92, 15);
        fade(l, [[t, 0], [t + 0.3, 100]]);
    }

    var tDrop = 10.35;                     // files land in the panel
    var tMenu = 12.65, tPick = 13.6;       // menu opens, JPEG chosen
    var tSave = 15.8;                      // Save pressed

    wl("window_base");

    var titleC = wl("title_center"), titleT = wl("title_top");
    fade(titleC, [[tDrop + 0.2, 100], [tDrop + 0.4, 0]]);
    fade(titleT, [[tDrop + 0.2, 0], [tDrop + 0.4, 100]]);

    var tbE = wl("toolbar_empty"), tbF = wl("toolbar_full");
    fade(tbE, [[tDrop + 0.2, 100], [tDrop + 0.4, 0]]);
    fade(tbF, [[tDrop + 0.2, 0], [tDrop + 0.45, 100]]);

    var dz = wl("dropzone"), dzHi = wl("dropzone_hi");
    fade(dz, [[tDrop + 0.05, 100], [tDrop + 0.25, 0]]);
    fade(dzHi, [[tDrop - 0.45, 0], [tDrop - 0.25, 100], [tDrop + 0.05, 100], [tDrop + 0.25, 0]]);

    var well = wl("left_well");
    fade(well, [[tDrop + 0.05, 0], [tDrop + 0.25, 100]]);
    for (var i = 0; i < 5; i++) slideIn(wl("left_row_" + i), tDrop + 0.15 + 0.07 * i);

    var ph = wl("right_placeholder");
    fade(ph, [[tPick + 0.15, 100], [tPick + 0.3, 0]]);
    var rh = wl("right_header");
    fade(rh, [[tPick + 0.25, 0], [tPick + 0.45, 100]]);

    for (i = 0; i < 5; i++) {
        var tin = tPick + 0.3 + 0.07 * i, tsv = tSave + 0.3 + 0.05 * i;
        var row = wl("right_row_" + i);
        slideIn(row, tin);
        fade(row, [[tsv, 100], [tsv + 0.2, 0]]);
        var saved = wl("right_row_saved_" + i);
        fade(saved, [[tsv, 0], [tsv + 0.2, 100]]);
        var chk = wl("check_" + i);
        anchorAt(chk, 721, 125 + 48 * i);
        var tc = tPick + 0.75 + 0.12 * i;
        fade(chk, [[tc, 0], [tc + 0.08, 100]]);
        anim(chk.transform.scale, [[tc, [0, 0]], [tc + 0.2, [58, 58]], [tc + 0.36, [50, 50]]], 60, 40);
    }

    var popPng = wl("popup_png"), popJpg = wl("popup_jpeg");
    hold(popPng.transform.opacity, [[0, 100], [tPick + 0.1, 0]]);
    hold(popJpg.transform.opacity, [[0, 0], [tPick + 0.1, 100]]);

    var hL = wl("hint_lossless"), hQ = wl("hint_quality"), hS = wl("hint_saved");
    hold(hL.transform.opacity, [[0, 100], [tPick + 0.1, 0]]);
    fade(hQ, [[tPick + 0.1, 0], [tPick + 0.25, 100], [tSave + 0.25, 100], [tSave + 0.4, 0]]);
    fade(hS, [[tSave + 0.3, 0], [tSave + 0.5, 100]]);

    var bD = wl("btn_disabled"), bS = wl("btn_save"), bF = wl("btn_show");
    var tReady = tPick + 1.4;
    fade(bD, [[tReady, 100], [tReady + 0.15, 0]]);
    fade(bS, [[tReady, 0], [tReady + 0.15, 100], [tSave + 0.25, 100], [tSave + 0.37, 0]]);
    fade(bF, [[tSave + 0.25, 0], [tSave + 0.37, 100]]);
    anchorAt(bS, 704, 406);
    anim(bS.transform.scale, [[tSave - 0.05, [50, 50]], [tSave + 0.07, [47, 47]], [tSave + 0.3, [50, 50]]], 60, 40);

    var mP = wl("menu_png"), mJ = wl("menu_jpeg");
    anchorAt(mP, 174, 388); anchorAt(mJ, 174, 388);
    var tHi = tMenu + 0.5;
    hold(mP.transform.opacity, [[0, 0], [tMenu, 100], [tHi, 0]]);
    anim(mP.transform.scale, [[tMenu, [48.5, 48.5]], [tMenu + 0.18, [50, 50]]], 85, 20);
    hold(mJ.transform.opacity, [[0, 0], [tHi, 100]]);
    fade(mJ, [[tPick + 0.05, 100], [tPick + 0.22, 0]]);

    // Dragged files and the pointer.
    var cur = { start: wp(-250, 360), drop: wp(175, 206) };
    var offsets = [[24, 28], [30, 22], [18, 32], [34, 30], [26, 26]], rots = [-11, 7, -4, 12, 1];
    for (i = 0; i < 5; i++) {
        var c = win.layers.add(img("card_" + i));
        c.name = "drag card " + i;
        c.motionBlur = true;
        var o = [offsets[i][0] * S, offsets[i][1] * S], lag = 0.035 * (4 - i);
        c.transform.scale.setValue([50, 50]);
        c.transform.rotation.setValue(rots[i]);
        anim(c.transform.position, [[9.25 + lag, [cur.start[0] + o[0], cur.start[1] + o[1]]],
                                    [tDrop - 0.1 + lag, [cur.drop[0] + o[0], cur.drop[1] + o[1]]]], 85, 35);
        fade(c, [[9.25, 0], [9.4, 100], [tDrop + 0.02, 100], [tDrop + 0.22, 0]]);
        anim(c.transform.scale, [[tDrop, [50, 50]], [tDrop + 0.22, [36, 36]]], 40, 60);
        c.inPoint = 9.2; c.outPoint = tDrop + 0.3;
    }

    var pointer = win.layers.add(img("cursor"));
    pointer.name = "pointer";
    pointer.motionBlur = true;
    pointer.transform.anchorPoint.setValue([28, 28]);
    pointer.transform.scale.setValue([50, 50]);
    var P = pointer.transform.position;
    anim(P, [[9.25, cur.start], [tDrop - 0.1, cur.drop]], 85, 35);
    anim(P, [[tDrop + 0.3, cur.drop], [11.7, wp(300, 300)]], 85, 40);
    anim(P, [[12.05, wp(300, 300)], [tMenu - 0.1, wp(178, 409)]], 88, 30);
    anim(P, [[tMenu + 0.15, wp(178, 409)], [tHi + 0.1, wp(156, 121)]], 88, 30);
    anim(P, [[tPick + 0.3, wp(156, 121)], [tSave - 0.25, wp(703, 409)]], 88, 30);
    anim(P, [[tSave + 0.45, wp(703, 409)], [17.6, wp(640, 350)]], 85, 40);
    fade(pointer, [[9.25, 0], [9.4, 100]]);
    function click(t) { anim(pointer.transform.scale, [[t - 0.06, [50, 50]], [t + 0.04, [44, 44]], [t + 0.2, [50, 50]]], 60, 40); }
    click(tMenu - 0.05); click(tPick - 0.05); click(tSave);

    // ============================================================ main film

    var bg = main.layers.addSolid(BG, "Background", 1920, 1080, 1, DUR);
    var glow = main.layers.addShape();
    glow.name = "Soft light";
    var gv = glow.property("ADBE Root Vectors Group").addProperty("ADBE Vector Group").property("ADBE Vectors Group");
    gv.addProperty("ADBE Vector Shape - Ellipse").property("ADBE Vector Ellipse Size").setValue([1700, 900]);
    gv.addProperty("ADBE Vector Graphic - Fill").property("ADBE Vector Fill Color").setValue(WHITE);
    glow.transform.opacity.setValue(85);
    blurOf(glow).setValue(260);
    anim(glow.transform.scale, [[0, [100, 100]], [DUR, [112, 112]]], 33, 33);

    // ---- 1. icon + wordmark
    var icon = main.layers.add(img("icon"));
    icon.name = "Icon";
    icon.transform.position.setValue([960, 430]);
    softShadow(icon, 0.16, 18, 60);
    anim(icon.transform.scale, [[0.3, [27, 27]], [1.6, [33, 33]]], 92, 15);
    reveal(icon, 0.3, { d: 1.1, dy: 0, blur: 40 });
    var word = text(main, "Swaprr", 120, F_SEMI, INK, [960, 760], -25);
    reveal(word, 0.95);
    var tagline = text(main, "The image converter for Mac.", 38, F_REG, GREY, [960, 832], -5);
    reveal(tagline, 1.3);
    conceal(icon, 3.2, { dy: -24 }); conceal(word, 3.27); conceal(tagline, 3.32);
    icon.outPoint = 3.8;

    // ---- 2. the promise
    var l1 = text(main, "Convert any image.", 128, F_SEMI, INK, [960, 586], -30);
    l1.inPoint = 3.8; reveal(l1, 3.85); conceal(l1, 5.75);
    var l2 = text(main, "Without losing quality.", 128, F_SEMI, INK, [960, 586], -30);
    l2.inPoint = 6.0; reveal(l2, 6.05); conceal(l2, 7.6);

    // ---- 3. the app
    var camera = main.layers.addNull(DUR);
    camera.name = "Camera push";
    camera.transform.anchorPoint.setValue([0, 0]);
    camera.transform.position.setValue([960, 540]);
    anim(camera.transform.scale, [[8.6, [100, 100]], [19.3, [105, 105]]], 40, 40);
    var winL = main.layers.add(win);
    winL.name = "App Window";
    winL.motionBlur = true;
    winL.parent = camera;
    winL.transform.position.setValue([0, 0]);
    winL.inPoint = 7.9; winL.outPoint = 19.4;
    anim(winL.transform.position, [[7.95, [0, 110]], [9.1, [0, 0]]], 92, 15);
    anim(winL.transform.scale, [[7.95, [94, 94]], [9.1, [100, 100]]], 92, 15);
    anim(winL.transform.opacity, [[7.95, 0], [8.5, 100], [18.75, 100], [19.3, 0]], 60, 40);
    anim(blurOf(winL), [[18.75, 0], [19.3, 16]], 30, 70);
    anim(winL.transform.position, [[18.75, [0, 0]], [19.3, [0, -30]]], 30, 70);
    camera.moveToEnd(); bg.moveToEnd();

    var captions = [["Drop in any image.", 8.7, 11.85], ["Pick a format.", 12.05, 15.25], ["Save it next to the original.", 15.45, 18.6]];
    for (i = 0; i < captions.length; i++) {
        var cap = text(main, captions[i][0], 62, F_SEMI, INK, [960, 172], -15);
        cap.inPoint = captions[i][1];
        reveal(cap, captions[i][1], { dy: 22 });
        conceal(cap, captions[i][2]);
    }

    // ---- 4. formats
    var head = text(main, "Every format you need.", 96, F_SEMI, INK, [960, 392], -25);
    head.inPoint = 19.5; reveal(head, 19.55); conceal(head, 23.95);

    var formats = [["JPEG", "PNG", "HEIC", "WebP", "AVIF", "TIFF"], ["GIF", "BMP", "ICO", "ICNS", "PDF"]];
    var PH = 88, GAP = 22, FS = 40, k = 0;
    for (var r = 0; r < formats.length; r++) {
        var labels = [], widths = [], total = 0;
        for (i = 0; i < formats[r].length; i++) {
            var tl = text(main, formats[r][i], FS, F_MED, INK, [0, 0], 0);
            var w = tl.sourceRectAtTime(0, false).width + 70;
            labels.push(tl); widths.push(w); total += w + (i ? GAP : 0);
        }
        var x = 960 - total / 2, y = 560 + r * (PH + GAP);
        for (i = 0; i < labels.length; i++, k++) {
            var cx = x + widths[i] / 2;
            var pillL = roundedRect(main, "pill " + formats[r][i], widths[i], PH, PH / 2, WHITE, 9);
            softShadow(pillL, 0.06, 6, 24);
            pillL.transform.position.setValue([cx, y]);
            var hi = roundedRect(main, "pill hi " + formats[r][i], widths[i], PH, PH / 2, BLUE, 0);
            hi.parent = pillL; hi.transform.position.setValue([0, 0]);
            labels[i].parent = pillL; labels[i].transform.position.setValue([0, FS * 0.36]);
            labels[i].moveBefore(hi);
            var white = text(main, formats[r][i], FS, F_MED, WHITE, [0, 0], 0);
            white.parent = pillL; white.transform.position.setValue([0, FS * 0.36]);
            white.moveBefore(labels[i]);

            var t0 = 20.05 + 0.055 * k;
            pillL.inPoint = 19.9; pillL.outPoint = 24.6;
            pillL.motionBlur = true;
            anim(pillL.transform.opacity, [[t0, 0], [t0 + 0.35, 100]], 70, 30);
            anim(pillL.transform.position, [[t0, [cx, y + 36]], [t0 + 0.75, [cx, y]]], 92, 15);
            anim(pillL.transform.scale, [[t0, [92, 92]], [t0 + 0.75, [100, 100]]], 92, 15);
            // a wave of highlight runs across the formats, one after another
            var tw = 21.6 + 0.11 * k;
            anim(hi.transform.opacity, [[0, 0], [tw, 0], [tw + 0.18, 100], [tw + 0.55, 100], [tw + 0.85, 0]], 60, 40);
            anim(white.transform.opacity, [[0, 0], [tw, 0], [tw + 0.18, 100], [tw + 0.55, 100], [tw + 0.85, 0]], 60, 40);
            var te = 23.95 + 0.02 * k;
            anim(pillL.transform.opacity, [[te, 100], [te + 0.45, 0]], 40, 60);
            anim(blurOf(pillL), [[te, 0], [te + 0.45, 12]], 30, 70);
            for (var q = 0; q < 3; q++) {
                var ll = [labels[i], white, hi][q];
                ll.inPoint = 19.9; ll.outPoint = 24.6;
            }
            x += widths[i] + GAP;
        }
        x = 0;
    }

    // ---- 5. three promises
    var cols = [["Lossless.", "PNG, WebP and TIFF keep every pixel."],
                ["Private.", "Nothing ever leaves your Mac."],
                ["Free.", "Open source, on GitHub."]];
    for (i = 0; i < 3; i++) {
        var cxp = 960 + (i - 1) * 520, ts = 24.65 + 0.28 * i;
        var big = text(main, cols[i][0], 108, F_SEMI, INK, [cxp, 548], -25);
        big.inPoint = ts; reveal(big, ts); conceal(big, 28.55 + 0.04 * i);
        var sub = text(main, cols[i][1], 30, F_REG, GREY, [cxp, 612], -5);
        sub.inPoint = ts + 0.15; reveal(sub, ts + 0.15); conceal(sub, 28.6 + 0.04 * i);
    }

    // ---- 6. end card
    var icon2 = main.layers.add(img("icon"));
    icon2.name = "Icon (end)";
    icon2.inPoint = 29.1;
    icon2.transform.position.setValue([960, 390]);
    softShadow(icon2, 0.16, 16, 54);
    anim(icon2.transform.scale, [[29.15, [21, 21]], [30.4, [26, 26]]], 92, 15);
    reveal(icon2, 29.15, { d: 1.0, dy: 0, blur: 36 });
    var word2 = text(main, "Swaprr", 104, F_SEMI, INK, [960, 664], -25);
    word2.inPoint = 29.55; reveal(word2, 29.55);
    var dl = text(main, "Download it free for Mac", 36, F_REG, GREY, [960, 736], -5);
    dl.inPoint = 29.85; reveal(dl, 29.85);
    var url = text(main, "github.com/Bernardinhoooo/Swaprr", 32, F_MED, BLUE, [960, 790], 0);
    url.inPoint = 30.05; reveal(url, 30.05);

    var outro = main.layers.addSolid(BG, "Fade out", 1920, 1080, 1, DUR);
    anim(outro.transform.opacity, [[0, 0], [33.1, 0], [34, 100]], 60, 40);

    // soundtrack (music + sound effects), made by make-audio.py
    $.evalFile(new File(ROOT + "add-audio.jsx"));

    // render queue item, ready to go
    var rq = proj.renderQueue.items.add(main);
    var om = rq.outputModule(1);
    log("templates: " + om.templates.join(", "));
    main.openInViewer();
    return main;
}

app.beginSuppressDialogs();
try { build(); log("OK"); } catch (e) { log("ERR " + e.toString() + " @ line " + e.line); }
app.endSuppressDialogs(false);

// Script file access is off in this After Effects, so the log travels inside a saved project.
var logFolder = app.project.items.addFolder("LOGSTART|" + LOG.join(" || ") + "|LOGEND");
app.project.save(new File(ROOT + "build-log.aep"));
logFolder.remove();
app.project.save(new File(ROOT + "Swaprr Launch Film.aep"));
