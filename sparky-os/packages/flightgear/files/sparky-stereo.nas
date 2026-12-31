# SPDX-License-Identifier: GPL-2.0-or-later
# Edition defaults. Explicit property overrides never write a person's files.
var root = props.globals;
var enabled = root.initNode('/sim/stereo/defaults-enabled', 1);
var cockpit = root.initNode('/sim/stereo/cockpit-distance-m', 1.2);
var chase = root.initNode('/sim/stereo/chase-distance-m', 2.0);
var separation = root.initNode('/sim/stereo/eye-separation-m', 0.065);

var apply = func {
    if (!enabled.getValue()) return;
    var index = getprop('/sim/current-view/view-number-raw');
    if (index == nil) return;
    var view = root.getNode('/sim/view[' ~ index ~ ']');
    if (view == nil) return;
    var distance = view.getNode('config/stereo-screen-distance-m');
    distance = distance == nil ? nil : distance.getValue();
    if (distance == nil)
        distance = (view.getNode('internal') != nil and view.getNode('internal').getValue())
            ? cockpit.getValue() : chase.getValue();
    var eyes = separation.getValue();
    if (distance != nil and distance > 0 and distance < 1e6 and
        eyes != nil and eyes > 0 and eyes < 1) {
        setprop('/sim/rendering/osg-displaysettings/screen-distance', distance);
        setprop('/sim/rendering/osg-displaysettings/eye-separation', eyes);
    }
};

foreach (var path; ['/sim/current-view/view-number-raw',
                   '/sim/stereo/defaults-enabled', '/sim/stereo/cockpit-distance-m',
                   '/sim/stereo/chase-distance-m', '/sim/stereo/eye-separation-m',
                   '/sim/signals/fdm-initialized', '/sim/signals/reinit'])
    setlistener(path, apply);
settimer(apply, 0);
