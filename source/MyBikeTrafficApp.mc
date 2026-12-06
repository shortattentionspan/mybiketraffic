// Modified by Mark, 2026: optional radar graph mode (see RadarGraph.mc).
// Original work: kartoone/mybiketraffic, licensed under the Apache License 2.0 (see LICENSE).

using Toybox.Application;

class MyBikeTrafficApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    // onStart() is called on application start up
    function onStart(state) {
    }

    // onStop() is called when your application is exiting
    function onStop(state) {
    }

    //! Return the initial view of your application here
    function getInitialView() {
        return [ new MyBikeTrafficView([readProp("displayTotalPosition", 1), readProp("displayLapPosition", 0), readProp("displaySpeedRelativePosition", 0), readProp("displaySpeedAbsolutePosition", 2), readProp("displaySpeedLastPosition", 0), readProp("displayClosestDistPosition", 0), readProp("displayMode", 0), readProp("graphRange", 150)]) ];
    }

    // read an app setting, falling back to the default if it is missing
    function readProp(key, dflt) {
        var v = null;
        try {
            v = Application.Properties.getValue(key);
        } catch (e) {
            v = null;
        }
        return v == null ? dflt : v;
    }

}