import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;

// HTTP to FORMA. Every call carries the watch token and the CSRF header FORMA requires on writes.
(:background)
module Api {
    const DEFAULT_SERVER = "__FORMA_SERVER__";

    function base() {
        var url = null;
        try {
            url = Application.Properties.getValue("ServerUrl");
        } catch (e) {
        }
        if (url == null || !(url instanceof String) || url.length() < 10) {
            url = DEFAULT_SERVER;
        }
        while (url.length() > 0 && url.substring(url.length() - 1, url.length()).equals("/")) {
            url = url.substring(0, url.length() - 1);
        }
        return url;
    }

    function headers(json) {
        var h = { "X-Forma-Csrf" => "1" };
        var token = Application.Storage.getValue("token");
        if (token != null) {
            h["Authorization"] = "Bearer " + token;
        }
        if (json) {
            h["Content-Type"] = Communications.REQUEST_CONTENT_TYPE_JSON;
        }
        return h;
    }

    function get(path, callback) {
        Communications.makeWebRequest(base() + path, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => headers(false),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    function post(path, body, callback) {
        Communications.makeWebRequest(base() + path, body, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => headers(true),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }
}
