import Toybox.Attention;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

// Drawing helpers that adapt to round (Forerunner, fenix, epix, Venu 3, vivoactive 6) and rectangular (Venu X1) screens.
module Layout {
    const ACCENT = 0xFF5C28;
    const MAKE = 0x2ECC71;
    const MISS = 0xE74C3C;
    const DIM = 0x8A8A8A;

    function isRound() {
        return System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_ROUND;
    }

    // Usable width of a text row centred at y: the chord of the circle on round screens.
    function widthAt(dc, y) {
        var w = dc.getWidth();
        if (!isRound()) {
            return w - 12;
        }
        var r = w / 2.0;
        var dy = (y - dc.getHeight() / 2.0).abs();
        if (dy >= r) {
            return 0;
        }
        return (2 * Math.sqrt(r * r - dy * dy) - 14).toNumber();
    }

    function clear(dc) {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
    }

    function clip(dc, text, font, maxW) {
        if (text == null) {
            return "";
        }
        if (dc.getTextWidthInPixels(text, font) <= maxW) {
            return text;
        }
        var s = text;
        while (s.length() > 1 && dc.getTextWidthInPixels(s + "...", font) > maxW) {
            s = s.substring(0, s.length() - 1);
        }
        return s + "...";
    }

    // The largest of the fonts (largest first) that fits the row; the text is clipped in the smallest if none does.
    function fit(dc, text, y, fonts) {
        var maxW = widthAt(dc, y);
        for (var i = 0; i < fonts.size(); i++) {
            if (dc.getTextWidthInPixels(text, fonts[i]) <= maxW) {
                return fonts[i];
            }
        }
        return fonts[fonts.size() - 1];
    }

    // Centred text at a fraction of the height (0..1), fitted to the row.
    function line(dc, frac, text, fonts, color) {
        var y = (dc.getHeight() * frac).toNumber();
        var font = fit(dc, text, y, fonts);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, y, font, clip(dc, text, font, widthAt(dc, y)), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function clock(seconds) {
        if (seconds == null || seconds < 0) {
            seconds = 0;
        }
        var s = seconds.toNumber();
        if (s >= 3600) {
            return (s / 3600).format("%d") + ":" + ((s % 3600) / 60).format("%02d") + ":" + (s % 60).format("%02d");
        }
        return (s / 60).format("%d") + ":" + (s % 60).format("%02d");
    }

    function kg(value) {
        if (value == null) {
            return "-";
        }
        var tenths = (value * 10 + 0.5).toNumber();
        return tenths % 10 == 0 ? (tenths / 10).format("%d") : (tenths / 10.0).format("%.1f");
    }

    function pace(seconds) {
        return (seconds / 60).format("%d") + ":" + (seconds % 60).format("%02d");
    }

    function hasUpDownButtons() {
        var ds = System.getDeviceSettings();
        if (ds has :inputButtons) {
            return (ds.inputButtons & System.BUTTON_INPUT_UP) != 0 && (ds.inputButtons & System.BUTTON_INPUT_DOWN) != 0;
        }
        return !ds.isTouchScreen;
    }

    function vibrate(strong) {
        if (Attention has :vibrate) {
            var profile = strong
                ? [new Attention.VibeProfile(80, 250), new Attention.VibeProfile(0, 120), new Attention.VibeProfile(80, 250)]
                : [new Attention.VibeProfile(50, 120)];
            Attention.vibrate(profile);
        }
    }

    function sportLabel(sport) {
        if ("run".equals(sport)) {
            return "Run";
        } else if ("ride".equals(sport)) {
            return "Ride";
        } else if ("basketball".equals(sport)) {
            return "Basketball";
        } else if ("strength".equals(sport)) {
            return "Strength";
        } else if ("mobility".equals(sport)) {
            return "Mobility";
        }
        return "Session";
    }
}
