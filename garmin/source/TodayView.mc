import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Today's sessions from FORMA, shown from the cache at once and refreshed when the view opens.
// UP/DOWN (or swipe) moves, START (or tap) opens, MENU syncs or unpairs.
class TodayView extends WatchUi.View {
    var selected = 0;
    private var _status = null;
    private var _loading = false;
    private var _h = 0;

    function initialize() {
        View.initialize();
    }

    function onShow() {
        if (Store.token() == null) {
            toPairing();
            return;
        }
        Sender.flush();
        if (Time.now().value() - Store.todayAt() > 60 || !fresh()) {
            refresh();
        }
    }

    function refresh() {
        if (_loading) {
            return;
        }
        _loading = true;
        _status = "Syncing...";
        Api.get("/api/watch/today", method(:onToday));
        WatchUi.requestUpdate();
    }

    function onToday(code, data) {
        _loading = false;
        if (code == 200 && data instanceof Dictionary) {
            Store.setToday(data);
            _status = null;
        } else if (code == 401) {
            Store.clearToken();
            toPairing();
            return;
        } else {
            _status = code < 0 ? "Offline" : "Sync failed (" + code + ")";
        }
        var n = sessions().size();
        if (selected >= n) {
            selected = n > 0 ? n - 1 : 0;
        }
        WatchUi.requestUpdate();
    }

    function toPairing() {
        var pair = new PairView();
        WatchUi.switchToView(pair, new PairDelegate(pair), WatchUi.SLIDE_IMMEDIATE);
    }

    function fresh() {
        var t = Store.today();
        if (!(t instanceof Dictionary)) {
            return false;
        }
        var d = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var local = d.year.format("%04d") + "-" + d.month.format("%02d") + "-" + d.day.format("%02d");
        return local.equals(t["date"]);
    }

    function sessions() {
        var t = Store.today();
        if (fresh() && t["sessions"] instanceof Array) {
            return t["sessions"];
        }
        return [];
    }

    function move(delta) {
        var n = sessions().size();
        if (n > 0) {
            selected = (selected + delta + n) % n;
            WatchUi.requestUpdate();
        }
    }

    function open() {
        var list = sessions();
        if (selected < list.size()) {
            var summary = list[selected];
            var loader = new SessionLoader(summary);
            WatchUi.pushView(loader, new SessionLoaderDelegate(loader), WatchUi.SLIDE_LEFT);
        } else {
            refresh();
        }
    }

    // A tap selects the row under the finger, or opens it if it's already selected.
    function tap(y) {
        var list = sessions();
        if (list.size() == 0 || _h == 0) {
            refresh();
            return;
        }
        var row = rowAt(y, list.size());
        if (row < 0) {
            return;
        }
        if (row == selected) {
            open();
        } else {
            selected = row;
            WatchUi.requestUpdate();
        }
    }

    // Rows: the selected one in the middle, one above and one below.
    private function rowY(offset) {
        return (_h * (0.5 + offset * 0.2)).toNumber();
    }

    private function rowAt(y, n) {
        for (var offset = -1; offset <= 1; offset++) {
            var idx = selected + offset;
            if (idx >= 0 && idx < n && (y - rowY(offset)).abs() < _h * 0.1) {
                return idx;
            }
        }
        return -1;
    }

    function onUpdate(dc) {
        _h = dc.getHeight();
        Layout.clear(dc);
        var t = Store.today();
        var header = "Today";
        if (fresh() && t["readiness"] != null) {
            header = "Ready " + t["readiness"].format("%d");
            if (t["band"] != null) {
                header = header + " | " + t["band"];
            }
        }
        Layout.line(dc, 0.14, header, [Graphics.FONT_TINY, Graphics.FONT_XTINY], Layout.ACCENT);

        var list = sessions();
        if (list.size() == 0) {
            var msg = _loading ? "Syncing..." : (fresh() ? "Rest day" : "No sessions yet");
            Layout.line(dc, 0.45, msg, [Graphics.FONT_MEDIUM, Graphics.FONT_SMALL], Graphics.COLOR_WHITE);
            if (fresh() && t["headline"] != null) {
                Layout.line(dc, 0.6, t["headline"], [Graphics.FONT_XTINY], Graphics.COLOR_LT_GRAY);
            }
        } else {
            for (var offset = -1; offset <= 1; offset++) {
                var idx = selected + offset;
                if (idx < 0 || idx >= list.size()) {
                    continue;
                }
                drawRow(dc, list[idx], rowY(offset), offset == 0);
            }
            if (list.size() > 1) {
                Layout.line(dc, 0.27, (selected + 1).format("%d") + "/" + list.size().format("%d"), [Graphics.FONT_XTINY], Layout.DIM);
            }
        }

        var footer = _status;
        var queued = Store.queue().size();
        if (footer == null && queued > 0) {
            footer = queued.format("%d") + (queued == 1 ? " result" : " results") + " to send";
        }
        if (footer != null) {
            Layout.line(dc, 0.86, footer, [Graphics.FONT_XTINY], Layout.DIM);
        }
    }

    private function drawRow(dc, s, y, active) {
        var done = "done".equals(s["state"]) || "partial".equals(s["state"]) || "skipped".equals(s["state"]);
        var titleColor = active ? Graphics.COLOR_WHITE : Layout.DIM;
        if (active) {
            var w = Layout.widthAt(dc, y);
            dc.setColor(0x222222, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle((dc.getWidth() - w) / 2, y - (_h * 0.09).toNumber(), w, (_h * 0.18).toNumber(), 8);
        }
        var title = (done ? "Done: " : "") + s["title"];
        var fonts = active ? [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY] : [Graphics.FONT_XTINY];
        var font = Layout.fit(dc, title, y, fonts);
        var detailY = y + (_h * 0.05).toNumber();
        var titleY = active ? y - (_h * 0.025).toNumber() : y;
        dc.setColor(titleColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, titleY, font, Layout.clip(dc, title, font, Layout.widthAt(dc, y)), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (active) {
            var detail = Layout.sportLabel(s["sport"]);
            if (s["time"] != null) {
                detail = detail + " | " + s["time"];
            }
            if (s["min"] != null) {
                detail = detail + " | " + s["min"].format("%d") + "'";
            }
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(dc.getWidth() / 2, detailY, Graphics.FONT_XTINY, Layout.clip(dc, detail, Graphics.FONT_XTINY, Layout.widthAt(dc, y)), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }
}

class TodayDelegate extends WatchUi.BehaviorDelegate {
    private var _view;

    function initialize(view) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() {
        _view.move(1);
        return true;
    }

    function onPreviousPage() {
        _view.move(-1);
        return true;
    }

    function onSelect() {
        _view.open();
        return true;
    }

    function onTap(event) {
        _view.tap(event.getCoordinates()[1]);
        return true;
    }

    function onMenu() {
        var menu = new WatchUi.Menu2({ :title => "FORMA" });
        menu.addItem(new WatchUi.MenuItem("Sync now", null, :sync, {}));
        menu.addItem(new WatchUi.MenuItem("Unpair this watch", "Pair again with a new code", :unpair, {}));
        WatchUi.pushView(menu, new TodayMenuDelegate(_view), WatchUi.SLIDE_UP);
        return true;
    }
}

class TodayMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _view;

    function initialize(view) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item) {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :sync) {
            Sender.flush();
            _view.refresh();
        } else if (id == :unpair) {
            Store.clearToken();
            _view.toPairing();
        }
    }
}
