import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// Pairing: the watch asks FORMA for a 6-character code and shows it; the owner types it in FORMA (More > Watch);
// the watch polls with its private secret and receives its own token once. Nothing secret is typed on the watch.
class PairView extends WatchUi.View {
    private var _timer = null;
    private var _pairingId = null;
    private var _secret = null;
    private var _code = null;
    private var _expiresAt = 0;
    private var _pollMs = 5000;
    private var _busy = false;
    private var _status = "Connecting...";
    private var _nextTry = 0;

    function initialize() {
        View.initialize();
    }

    function onShow() {
        _timer = new Timer.Timer();
        _timer.start(method(:tick), 1000, true);
        if (_code == null) {
            start();
        }
    }

    function onHide() {
        if (_timer != null) {
            _timer.stop();
            _timer = null;
        }
    }

    function start() {
        _busy = true;
        _code = null;
        _status = "Getting a code...";
        var ds = System.getDeviceSettings();
        Api.post("/api/watch/pair/start", { "model" => ds.partNumber, "appVersion" => "0.1.0" }, method(:onStart));
        WatchUi.requestUpdate();
    }

    function onStart(code, data) {
        _busy = false;
        if (code == 200 && data instanceof Dictionary) {
            _pairingId = data["pairingId"];
            _secret = data["secret"];
            _code = data["code"];
            _expiresAt = data["expiresAt"];
            if (data["pollSeconds"] != null) {
                _pollMs = data["pollSeconds"] * 1000;
            }
            _status = null;
            _nextTry = System.getTimer() + _pollMs;
        } else {
            _status = (code == 403 || code == 503) ? "Watch pairing is off on this server" : (code < 0 ? "Phone not connected" : "Server error " + code);
            _nextTry = System.getTimer() + 10000;
        }
        WatchUi.requestUpdate();
    }

    function tick() {
        var now = System.getTimer();
        if (!_busy && now >= _nextTry) {
            if (_code == null || Time.now().value() >= _expiresAt) {
                start();
            } else {
                _busy = true;
                Api.post("/api/watch/pair/poll", { "pairingId" => _pairingId, "secret" => _secret }, method(:onPoll));
            }
        }
        WatchUi.requestUpdate();
    }

    function onPoll(code, data) {
        _busy = false;
        _nextTry = System.getTimer() + _pollMs;
        if (code == 200 && data instanceof Dictionary && "paired".equals(data["state"]) && data["token"] != null) {
            Store.setToken(data["token"], data["name"]);
            Layout.vibrate(true);
            var today = new TodayView();
            WatchUi.switchToView(today, new TodayDelegate(today), WatchUi.SLIDE_LEFT);
            return;
        }
        if (code == 404 || code == 410) {
            _code = null; // expired or used: get a fresh code
            _nextTry = 0;
        } else if (code < 0) {
            _status = "Phone not connected";
        } else if (code == 200) {
            _status = null;
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc) {
        Layout.clear(dc);
        Layout.line(dc, 0.2, "Pair with FORMA", [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY], Layout.ACCENT);
        if (_code != null && _code.length() == 6) {
            Layout.line(dc, 0.45, _code.substring(0, 3) + " " + _code.substring(3, 6),
                [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_LARGE, Graphics.FONT_MEDIUM], Graphics.COLOR_WHITE);
            Layout.line(dc, 0.64, "FORMA > More > Watch", [Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_LT_GRAY);
            var left = _expiresAt - Time.now().value();
            Layout.line(dc, 0.78, _status != null ? _status : "Code expires in " + Layout.clock(left), [Graphics.FONT_XTINY], Layout.DIM);
        } else {
            Layout.line(dc, 0.5, _status != null ? _status : "...", [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_WHITE);
        }
    }
}

class PairDelegate extends WatchUi.BehaviorDelegate {
    private var _view;

    function initialize(view) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    // START asks for a new code (for example after typing a wrong one too many times).
    function onSelect() {
        _view.start();
        return true;
    }
}
