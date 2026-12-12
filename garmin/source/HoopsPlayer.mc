import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// Basketball player. Drills come in order with their sets:
//   shots drills: UP (or tap top half) = make, DOWN (or tap bottom half) = miss, BACK = undo; the set ends at the
//                 planned number of shots, or with START.
//   reps drills:  START when the set is done.
//   time drills:  START runs the countdown; the set ends when it reaches zero.
// Rest runs between sets with a vibration at the end (START skips it). MENU, or BACK with nothing to undo, opens
// Resume / Skip drill / Finish / Discard.
class HoopsPlayer extends WatchUi.View {
    enum { WORK, TIMING, REST, DONE }

    private var _detail;
    private var _steps;
    private var _recorder;
    private var _timer = null;
    private var _laps = [];
    private var _history = [];
    private var _idx = 0;
    private var _set = 1;
    private var _makes = 0;
    private var _attempts = 0;
    private var _phase = WORK;
    private var _left = 0;
    private var _h = 0;

    function initialize(detail) {
        View.initialize();
        _detail = detail;
        _steps = detail["steps"];
        _recorder = new Recorder("basketball");
        $.gRecorder = _recorder;
        resetSet();
    }

    function onShow() {
        _timer = new Timer.Timer();
        _timer.start(method(:tick), 1000, true);
    }

    function onHide() {
        if (_timer != null) {
            _timer.stop();
            _timer = null;
        }
    }

    private function step() {
        return _steps[_idx];
    }

    private function measure() {
        var m = step()["measure"];
        return m == null ? "reps" : m;
    }

    private function sets() {
        var s = step()["sets"];
        return s == null || s < 1 ? 1 : s;
    }

    private function targetShots() {
        var s = step()["shots"];
        return s == null || s < 1 ? 10 : s;
    }

    private function resetSet() {
        _makes = 0;
        _attempts = 0;
        _history = [];
        _phase = WORK;
        if (_idx < _steps.size() && "time".equals(measure())) {
            var sec = step()["sec"];
            _left = sec == null ? 60 : sec;
        }
    }

    function tick() {
        if (_phase == REST || _phase == TIMING) {
            _left -= 1;
            if (_left <= 3 && _left > 0) {
                Layout.vibrate(false);
            }
            if (_left <= 0) {
                if (_phase == TIMING) {
                    completeSet();
                } else {
                    Layout.vibrate(true);
                    resetSet();
                }
            }
        }
        WatchUi.requestUpdate();
    }

    function make() {
        if (_phase != WORK || !"shots".equals(measure())) {
            return;
        }
        _makes++;
        _attempts++;
        _history.add(true);
        afterShot();
    }

    function miss() {
        if (_phase != WORK || !"shots".equals(measure())) {
            return;
        }
        _attempts++;
        _history.add(false);
        afterShot();
    }

    private function afterShot() {
        if (_attempts >= targetShots()) {
            completeSet();
        } else {
            WatchUi.requestUpdate();
        }
    }

    // Undo the last shot. Returns false when there is nothing to undo.
    function undo() {
        if (_phase == WORK && _history.size() > 0) {
            var last = _history[_history.size() - 1];
            _history = _history.slice(0, _history.size() - 1);
            _attempts--;
            if (last) {
                _makes--;
            }
            WatchUi.requestUpdate();
            return true;
        }
        return false;
    }

    function primary() {
        if (_phase == REST) {
            resetSet();
        } else if (_phase == TIMING) {
            completeSet();
        } else if (_phase == WORK) {
            var m = measure();
            if ("time".equals(m)) {
                _phase = TIMING;
            } else if ("shots".equals(m)) {
                if (_attempts > 0) {
                    completeSet();
                }
            } else {
                completeSet();
            }
        }
        WatchUi.requestUpdate();
    }

    function tap(y) {
        if (_phase == WORK && "shots".equals(measure()) && _h > 0) {
            if (y < _h / 2) {
                make();
            } else {
                miss();
            }
        } else {
            primary();
        }
    }

    private function completeSet() {
        var s = step();
        var lap = { "step" => _idx, "set" => _set };
        if (s["key"] != null) {
            lap["key"] = s["key"];
        }
        var m = measure();
        if ("shots".equals(m)) {
            lap["makes"] = _makes;
            lap["attempts"] = _attempts;
            _recorder.lap(_makes, _attempts);
        } else if ("time".equals(m)) {
            var sec = s["sec"] == null ? 60 : s["sec"];
            lap["seconds"] = sec - (_left > 0 ? _left : 0);
            _recorder.lap(null, null);
        } else {
            if (s["reps"] != null) {
                lap["reps"] = s["reps"];
            }
            _recorder.lap(null, null);
        }
        _laps.add(lap);
        Layout.vibrate(false);

        var rest = s["rest"];
        if (_set < sets()) {
            _set++;
        } else {
            _idx++;
            _set = 1;
        }
        if (_idx >= _steps.size()) {
            finish();
            return;
        }
        resetSet();
        if (rest != null && rest > 0) {
            _phase = REST;
            _left = rest;
        }
        WatchUi.requestUpdate();
    }

    function skipDrill() {
        _idx++;
        _set = 1;
        if (_idx >= _steps.size()) {
            finish();
            return;
        }
        resetSet();
        WatchUi.requestUpdate();
    }

    function finish() {
        _phase = DONE;
        onHide();
        var done = new SessionFinish(_detail, _recorder, _laps, _recorder.startedAt);
        var rpe = new RpeView(done);
        WatchUi.switchToView(rpe, new RpeDelegate(rpe), WatchUi.SLIDE_LEFT);
    }

    function discard() {
        onHide();
        _recorder.finish(false);
        $.gRecorder = null;
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }

    function onUpdate(dc) {
        _h = dc.getHeight();
        Layout.clear(dc);
        if (_phase == DONE || _idx >= _steps.size()) {
            return;
        }
        var s = step();
        Layout.line(dc, 0.14, s["name"], [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_WHITE);
        Layout.line(dc, 0.25, "Set " + _set.format("%d") + "/" + sets().format("%d") + "  |  Drill " + (_idx + 1).format("%d") + "/" + _steps.size().format("%d"),
            [Graphics.FONT_XTINY], Layout.DIM);

        var m = measure();
        if (_phase == REST) {
            Layout.line(dc, 0.4, "REST", [Graphics.FONT_SMALL, Graphics.FONT_TINY], Layout.ACCENT);
            Layout.line(dc, 0.56, Layout.clock(_left), [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_LARGE], Graphics.COLOR_WHITE);
            Layout.line(dc, 0.7, "START to skip", [Graphics.FONT_XTINY], Layout.DIM);
        } else if ("shots".equals(m)) {
            var w = dc.getWidth();
            dc.setColor(0x1A1A1A, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(w / 6, _h / 2, w * 5 / 6, _h / 2);
            Layout.line(dc, 0.4, _makes.format("%d"), [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_LARGE], Layout.MAKE);
            Layout.line(dc, 0.6, (_attempts - _makes).format("%d") + " miss  |  " + _attempts.format("%d") + "/" + targetShots().format("%d"),
                [Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_LT_GRAY);
            var goal = s["makes"];
            var hint = Layout.hasUpDownButtons() ? "UP make  DOWN miss" : "Tap top make, bottom miss";
            Layout.line(dc, 0.72, goal != null ? "Goal " + goal.format("%d") + " makes" : hint, [Graphics.FONT_XTINY], Layout.DIM);
        } else if ("time".equals(m)) {
            Layout.line(dc, 0.47, Layout.clock(_left), [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_LARGE], _phase == TIMING ? Layout.ACCENT : Graphics.COLOR_WHITE);
            Layout.line(dc, 0.66, _phase == TIMING ? "START to end early" : "START to begin", [Graphics.FONT_XTINY], Layout.DIM);
        } else {
            var reps = s["reps"];
            Layout.line(dc, 0.45, reps != null ? reps.format("%d") : "-", [Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_LARGE], Graphics.COLOR_WHITE);
            Layout.line(dc, 0.62, "reps  |  START when done", [Graphics.FONT_XTINY], Layout.DIM);
        }

        var footer = Layout.clock(Time.now().value() - _recorder.startedAt);
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeartRate != null) {
            footer = footer + "  |  " + info.currentHeartRate.format("%d") + " bpm";
        }
        Layout.line(dc, 0.85, footer, [Graphics.FONT_XTINY], Layout.DIM);
    }
}

class HoopsDelegate extends WatchUi.BehaviorDelegate {
    private var _p;

    function initialize(player) {
        BehaviorDelegate.initialize();
        _p = player;
    }

    function onPreviousPage() {
        _p.make();
        return true;
    }

    function onNextPage() {
        _p.miss();
        return true;
    }

    function onSelect() {
        _p.primary();
        return true;
    }

    function onTap(event) {
        _p.tap(event.getCoordinates()[1]);
        return true;
    }

    function onBack() {
        if (!_p.undo()) {
            PlayerMenu.open(_p, "Skip drill");
        }
        return true;
    }

    function onMenu() {
        PlayerMenu.open(_p, "Skip drill");
        return true;
    }
}

// Resume / Skip / Finish / Discard for both players.
module PlayerMenu {
    function open(player, skipLabel) {
        var menu = new WatchUi.Menu2({ :title => "Session" });
        menu.addItem(new WatchUi.MenuItem("Resume", null, :resume, {}));
        menu.addItem(new WatchUi.MenuItem(skipLabel, null, :skip, {}));
        menu.addItem(new WatchUi.MenuItem("Finish and save", null, :finish, {}));
        menu.addItem(new WatchUi.MenuItem("Discard", "Nothing is saved", :discard, {}));
        WatchUi.pushView(menu, new PlayerMenuDelegate(player), WatchUi.SLIDE_UP);
    }
}

class PlayerMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _p;

    function initialize(player) {
        Menu2InputDelegate.initialize();
        _p = player;
    }

    function onSelect(item) {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :skip) {
            _p.skipDrill();
        } else if (id == :finish) {
            _p.finish();
        } else if (id == :discard) {
            _p.discard();
        }
    }
}
