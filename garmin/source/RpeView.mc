import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// "How hard was it?" on the 1-10 RPE scale. UP/DOWN (or tap top/bottom) changes it, START (or tap the middle) saves,
// BACK saves without a rating.
class RpeView extends WatchUi.View {
    var value = 6;
    private var _finish;
    private var _h = 0;
    private var _saved = false;

    function initialize(finish) {
        View.initialize();
        _finish = finish;
    }

    function change(delta) {
        var v = value + delta;
        value = v < 1 ? 1 : (v > 10 ? 10 : v);
        WatchUi.requestUpdate();
    }

    function save(rated) {
        if (_saved) {
            return;
        }
        _saved = true;
        _finish.complete(rated ? value : null);
    }

    function tap(y) {
        if (_h == 0) {
            return;
        }
        if (y < _h / 3) {
            change(1);
        } else if (y > _h * 2 / 3) {
            change(-1);
        } else {
            save(true);
        }
    }

    function onUpdate(dc) {
        _h = dc.getHeight();
        Layout.clear(dc);
        Layout.line(dc, 0.2, "How hard was it?", [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_WHITE);
        Layout.line(dc, 0.47, value.format("%d"), [Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_LARGE], Layout.ACCENT);
        Layout.line(dc, 0.66, label(value), [Graphics.FONT_TINY, Graphics.FONT_XTINY], Graphics.COLOR_LT_GRAY);
        Layout.line(dc, 0.8, "START to save", [Graphics.FONT_XTINY], Layout.DIM);
    }

    private function label(v) {
        if (v <= 2) {
            return "Very easy";
        } else if (v <= 4) {
            return "Easy";
        } else if (v <= 6) {
            return "Moderate";
        } else if (v <= 8) {
            return "Hard";
        } else if (v == 9) {
            return "Very hard";
        }
        return "Max effort";
    }
}

class RpeDelegate extends WatchUi.BehaviorDelegate {
    private var _view;

    function initialize(view) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onPreviousPage() {
        _view.change(1);
        return true;
    }

    function onNextPage() {
        _view.change(-1);
        return true;
    }

    function onSelect() {
        _view.save(true);
        return true;
    }

    function onTap(event) {
        _view.tap(event.getCoordinates()[1]);
        return true;
    }

    function onBack() {
        _view.save(false);
        return true;
    }
}
