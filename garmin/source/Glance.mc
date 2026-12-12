import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// The glance: today's next open session from the list the background keeps fresh. Self-contained (glance memory is small).
(:glance)
class FormaGlance extends WatchUi.GlanceView {

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        var title = "FORMA";
        var detail = "Open to pair";
        if (Application.Storage.getValue("token") != null) {
            detail = "Open to sync";
            var today = Application.Storage.getValue("today");
            if (today instanceof Dictionary && localDate().equals(today["date"])) {
                detail = "Rest day";
                var open = 0;
                var sessions = today["sessions"];
                if (sessions instanceof Array) {
                    for (var i = 0; i < sessions.size(); i++) {
                        var s = sessions[i];
                        var state = s["state"];
                        if ("planned".equals(state) || "inProgress".equals(state) || "missed".equals(state)) {
                            if (open == 0) {
                                title = s["title"];
                                detail = describe(s);
                            }
                            open++;
                        }
                    }
                    if (open == 0 && sessions.size() > 0) {
                        detail = "All done today";
                    } else if (open > 1) {
                        detail = detail + " +" + (open - 1);
                    }
                }
                var readiness = today["readiness"];
                if (readiness != null && open == 0) {
                    detail = detail + " | Ready " + readiness.format("%d");
                }
            }
        }
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, h * 3 / 10, Graphics.FONT_TINY, clip(dc, title, Graphics.FONT_TINY, w), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, h * 3 / 4, Graphics.FONT_XTINY, clip(dc, detail, Graphics.FONT_XTINY, w), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function describe(s) {
        var parts = "";
        if (s["time"] != null) {
            parts = s["time"];
        }
        if (s["min"] != null) {
            parts = parts + (parts.length() > 0 ? " | " : "") + s["min"].format("%d") + " min";
        }
        return parts.length() > 0 ? parts : s["sport"];
    }

    private function clip(dc, text, font, maxW) {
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

    private function localDate() {
        var d = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return d.year.format("%04d") + "-" + d.month.format("%02d") + "-" + d.day.format("%02d");
    }
}
