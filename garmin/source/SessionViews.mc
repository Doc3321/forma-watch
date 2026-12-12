import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Loads a session's steps (falling back to the copy cached on the watch) and opens the right player.
class SessionLoader extends WatchUi.View {
    private var _summary;
    private var _status = "Loading...";
    private var _busy = false;

    function initialize(summary) {
        View.initialize();
        _summary = summary;
    }

    function onShow() {
        if (!_busy) {
            load();
        }
    }

    function load() {
        _busy = true;
        _status = "Loading...";
        Api.get("/api/watch/sessions/" + _summary["key"], method(:onSession));
        WatchUi.requestUpdate();
    }

    function onSession(code, data) {
        _busy = false;
        var detail = null;
        if (code == 200 && data instanceof Dictionary) {
            detail = data;
            Store.setSession(_summary["key"], data);
        } else if (code == 401) {
            Store.clearToken();
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            return;
        } else {
            detail = Store.session(_summary["key"]);
        }
        if (detail == null) {
            _status = code < 0 ? "Offline. START to retry" : (code == 404 ? "Session moved or removed" : "Error " + code + ". START to retry");
            WatchUi.requestUpdate();
            return;
        }
        SessionRouter.open(detail);
    }

    function onUpdate(dc) {
        Layout.clear(dc);
        Layout.line(dc, 0.38, _summary["title"], [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_WHITE);
        Layout.line(dc, 0.58, _status, [Graphics.FONT_XTINY], Layout.DIM);
    }
}

class SessionLoaderDelegate extends WatchUi.BehaviorDelegate {
    private var _loader;

    function initialize(loader) {
        BehaviorDelegate.initialize();
        _loader = loader;
    }

    function onSelect() {
        _loader.load();
        return true;
    }
}

module SessionRouter {
    // Replaces the loader with the player for the session's sport.
    function open(detail) {
        var sport = detail["sport"];
        var steps = detail["steps"];
        var hasSteps = steps instanceof Array && steps.size() > 0;
        if ("basketball".equals(sport) && hasSteps) {
            var hoops = new HoopsPlayer(detail);
            WatchUi.switchToView(hoops, new HoopsDelegate(hoops), WatchUi.SLIDE_LEFT);
        } else if (("strength".equals(sport) || "mobility".equals(sport)) && hasSteps) {
            var lift = new StrengthPlayer(detail);
            WatchUi.switchToView(lift, new StrengthDelegate(lift), WatchUi.SLIDE_LEFT);
        } else {
            WatchUi.switchToView(runMenu(detail), new RunMenuDelegate(detail), WatchUi.SLIDE_LEFT);
        }
    }

    function canLoadFit() {
        return (Toybox has :PersistedContent) && (Communications has :HTTP_RESPONSE_CONTENT_TYPE_FIT);
    }

    // Runs and rides are done in Garmin's own activity: this menu hands the workout over and takes the RPE afterwards.
    function runMenu(detail) {
        var menu = new WatchUi.Menu2({ :title => detail["title"] });
        if (detail["fit"] == true && canLoadFit()) {
            menu.addItem(new WatchUi.MenuItem("Start workout", "Opens in Garmin Workouts", :fit, {}));
        } else if (detail["intervals"] == true && ("run".equals(detail["sport"]) || "ride".equals(detail["sport"]))) {
            menu.addItem(new WatchUi.MenuItem("In your Workouts", "Synced via intervals.icu", :none, {}));
        }
        menu.addItem(new WatchUi.MenuItem("Rate effort", "After the session", :rpe, {}));
        var steps = detail["steps"];
        if (steps instanceof Array) {
            for (var i = 0; i < steps.size(); i++) {
                menu.addItem(new WatchUi.MenuItem(steps[i]["name"], dose(steps[i]), :none, {}));
            }
        }
        if (detail["notes"] != null) {
            menu.addItem(new WatchUi.MenuItem("Notes", detail["notes"], :none, {}));
        }
        return menu;
    }

    function dose(step) {
        var parts = "";
        if (step["m"] != null) {
            var m = step["m"];
            parts = m >= 1000 ? (m / 1000.0).format("%.1f") + " km" : m.format("%d") + " m";
        } else if (step["sec"] != null) {
            parts = Layout.clock(step["sec"]);
        }
        if (step["pf"] != null && step["ps"] != null) {
            parts = parts + " @ " + Layout.pace(step["pf"]) + "-" + Layout.pace(step["ps"]);
        } else if (step["hlo"] != null && step["hhi"] != null) {
            parts = parts + " HR " + step["hlo"].format("%d") + "-" + step["hhi"].format("%d");
        }
        return parts.length() > 0 ? parts : null;
    }
}

class RunMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _detail;

    function initialize(detail) {
        Menu2InputDelegate.initialize();
        _detail = detail;
    }

    function onSelect(item) {
        var id = item.getId();
        if (id == :fit) {
            var loader = new FitLoader(_detail);
            WatchUi.pushView(loader, new WatchUi.BehaviorDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :rpe) {
            var key = _detail["key"];
            var now = Time.now().value();
            var started = Store.handoff(key);
            if (started == null || now - started > 8 * 3600) {
                var min = _detail["min"] != null ? _detail["min"] : 60;
                started = now - min * 60;
            }
            var finish = new SessionFinish(_detail, null, [], started);
            var rpe = new RpeView(finish);
            WatchUi.pushView(rpe, new RpeDelegate(rpe), WatchUi.SLIDE_LEFT);
        }
    }
}

// Downloads the workout as FIT; Connect IQ files it in the watch's workouts and the app hands over to the native player,
// which records the run with full GPS and running dynamics. The hand-off time lets FORMA pair the RPE with the run later.
class FitLoader extends WatchUi.View {
    private var _detail;
    private var _status = "Loading workout...";

    function initialize(detail) {
        View.initialize();
        _detail = detail;
        Communications.makeWebRequest(Api.base() + "/api/watch/sessions/" + detail["key"] + "/workout.fit", null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => Api.headers(false),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_FIT
        }, method(:onFit));
    }

    function onFit(code, data) {
        if (code == 200 && data != null) {
            var workout = data.next();
            if (workout != null) {
                Store.setHandoff(_detail["key"]);
                System.exitTo(workout.toIntent());
                return;
            }
        }
        if (code == 401) {
            Store.clearToken();
        }
        _status = code < 0 ? "Phone not connected" : (code == 409 ? "No workout for this session" : "Could not load (" + code + ")");
        WatchUi.requestUpdate();
    }

    function onUpdate(dc) {
        Layout.clear(dc);
        Layout.line(dc, 0.4, _detail["title"], [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_WHITE);
        Layout.line(dc, 0.6, _status, [Graphics.FONT_XTINY], Layout.DIM);
    }
}

// Ends any session: saves the recording, queues the result, sends it, and shows where it stands.
class SessionFinish {
    private var _detail;
    private var _recorder;
    private var _laps;
    private var _startedAt;

    function initialize(detail, recorder, laps, startedAt) {
        _detail = detail;
        _recorder = recorder;
        _laps = laps;
        _startedAt = startedAt;
    }

    function complete(rpe) {
        var hr = [null, null];
        if (_recorder != null) {
            hr = _recorder.heartRate();
            _recorder.finish(true);
            $.gRecorder = null;
        }
        var result = Results.build(_detail["key"], _detail["sport"], _startedAt, Time.now().value(), rpe, hr[0], hr[1], _laps);
        Store.enqueue(result);
        Store.markDone(_detail["key"]);
        Sender.flush();
        var done = new DoneView(_detail["title"]);
        WatchUi.switchToView(done, new DoneDelegate(), WatchUi.SLIDE_LEFT);
    }
}

class DoneView extends WatchUi.View {
    private var _title;

    function initialize(title) {
        View.initialize();
        _title = title;
    }

    function onUpdate(dc) {
        Layout.clear(dc);
        Layout.line(dc, 0.32, "Saved", [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM], Layout.MAKE);
        Layout.line(dc, 0.5, _title, [Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_WHITE);
        var queued = Store.queue().size();
        var line = queued == 0 ? "Sent to FORMA" : (Sender.busy ? "Sending to FORMA..." : "Will send when online");
        Layout.line(dc, 0.66, line, [Graphics.FONT_XTINY], Layout.DIM);
    }
}

class DoneDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }
}
