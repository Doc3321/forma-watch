import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Time;

// Records the session as a real Garmin activity (heart rate, calories, laps) so it lands in Garmin Connect too.
// Basketball laps carry makes/attempts; strength laps carry reps/load as developer fields.
class Recorder {
    var startedAt;
    private var _session = null;
    private var _a = null;
    private var _b = null;
    private var _basketball;

    function initialize(sport) {
        startedAt = Time.now().value();
        _basketball = "basketball".equals(sport);
        if (!(Toybox has :ActivityRecording)) {
            return;
        }
        try {
            var options = { :name => _basketball ? "Basketball" : ("mobility".equals(sport) ? "Mobility" : "Strength") };
            if (_basketball) {
                options[:sport] = Activity.SPORT_BASKETBALL;
            } else {
                options[:sport] = Activity.SPORT_TRAINING;
                if (!"mobility".equals(sport)) {
                    options[:subSport] = Activity.SUB_SPORT_STRENGTH_TRAINING;
                }
            }
            _session = ActivityRecording.createSession(options);
            if (_basketball) {
                _a = _session.createField("makes", 0, FitContributor.DATA_TYPE_UINT16, { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "shots" });
                _b = _session.createField("attempts", 1, FitContributor.DATA_TYPE_UINT16, { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "shots" });
            } else {
                _a = _session.createField("reps", 0, FitContributor.DATA_TYPE_UINT16, { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "reps" });
                _b = _session.createField("load", 1, FitContributor.DATA_TYPE_FLOAT, { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "kg" });
            }
            _session.start();
        } catch (e) {
            _session = null;
        }
    }

    function lap(a, b) {
        if (_session == null) {
            return;
        }
        try {
            if (_a != null && a != null) {
                _a.setData(a);
            }
            if (_b != null && b != null) {
                _b.setData(_basketball ? b : b.toFloat());
            }
            _session.addLap();
        } catch (e) {
        }
    }

    // [average, max] heart rate so far, or nulls.
    function heartRate() {
        var info = Activity.getActivityInfo();
        if (info == null) {
            return [null, null];
        }
        return [info.averageHeartRate, info.maxHeartRate];
    }

    function finish(save) {
        if (_session == null) {
            return;
        }
        try {
            if (_session.isRecording()) {
                _session.stop();
            }
            if (save) {
                _session.save();
            } else {
                _session.discard();
            }
        } catch (e) {
        }
        _session = null;
    }
}
