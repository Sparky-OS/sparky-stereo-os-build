// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

#include "cameraservice.h"

#include <KLocalizedString>

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSet>
#include <QThread>

#include <unistd.h>

#include <cmath>
#include <linux/videodev2.h>

using namespace Sparky::Camera;

QList<CameraInfo> Sparky::Camera::listCameras(QString *error)
{
    QList<CameraInfo> result;
    const NodeList nodes = listCameraNodes();
    *error = nodes.error;
    for (const CameraNode &n : nodes.cameras) {
        CameraInfo info;
        info.node = n;
        if (n.api == QLatin1String("v4l2")) {
            V4l2Camera device(n.v4l2Path);
            if (device.isOpen()) {
                info.card = device.card();
                info.busInfo = device.busInfo();
                info.key = cameraKey(info.busInfo, info.card);
            } else {
                info.openError = device.openError();
                info.note = V4l2Camera::explain({false, device.openError(), QStringLiteral("open")}, n.description);
            }
        } else {
            info.note = i18n("%1 is not a V4L2 camera, so its controls are not available here.", n.description);
        }
        result.append(info);
    }
    return result;
}

CameraInfo Sparky::Camera::findCamera(const QString &nodeName, QString *error, int waitMs)
{
    QElapsedTimer waited;
    waited.start();
    while (true) {
        error->clear();
        for (const CameraInfo &c : listCameras(error)) {
            if (c.node.name == nodeName) {
                return c;
            }
        }
        if (waited.elapsed() >= waitMs) {
            break;
        }
        QThread::msleep(250);
    }
    if (error->isEmpty()) {
        *error = i18n("No camera called %1 is present.", nodeName);
    }
    return {};
}

namespace
{
// One problem for each camera and cause (Daniel 2026-11-02: a failure that must be kept goes to the one engine). The key is the
// cause and the camera; the engine keeps it once, however often the choice fails, and the next successful apply clears it.
QString problemKey(const QString &cause, const QString &cameraKey)
{
    QString key = cause + QLatin1Char(':') + cameraKey;
    for (QChar &c : key) {
        if (!c.isLetterOrNumber() && QStringLiteral("_@+-.:").indexOf(c) < 0) {
            c = QLatin1Char('_');
        }
    }
    return key.left(120);
}

void keepProblem(const QString &key, const QString &message, const QStringList &arguments)
{
    QProcess::execute(QStringLiteral("sparky-stereo-problems"),
                      QStringList{QStringLiteral("keep"), QStringLiteral("--person"), QStringLiteral("--quiet"), QStringLiteral("sparky-stereo-camera"), key, message} + arguments);
}

void clearProblem(const QString &key)
{
    QProcess::execute(QStringLiteral("sparky-stereo-problems"), {QStringLiteral("clear"), QStringLiteral("sparky-stereo-camera"), key});
}

QString modeText(const Mode &m)
{
    return QStringLiteral("%1 %2x%3 %4 fps").arg(m.fourcc).arg(m.size.width).arg(m.size.height).arg(m.fps);
}

// What the journal says about a control that is not a setting: only the rule's answer, in words (keepRule)
QString keepWords(Keep keep)
{
    switch (keep) {
    case Keep::Motion:
        return QStringLiteral("a motion control (relative or speed)");
    case Keep::WriteOnly:
        return QStringLiteral("write-only");
    case Keep::ReadOnly:
        return QStringLiteral("read-only");
    case Keep::Volatile:
        return QStringLiteral("it changes by itself (volatile)");
    case Keep::Action:
        return QStringLiteral("an action (execute on write)");
    case Keep::NoRange:
        return QStringLiteral("it has no range");
    case Keep::Payload:
        return QStringLiteral("an array or compound value");
    case Keep::NotEditable:
        return QStringLiteral("a kind this page cannot change");
    case Keep::Button:
        return QStringLiteral("a button");
    case Keep::Setting:
        break;
    }
    return QStringLiteral("a setting");
}

bool sameMode(const Mode &a, const Mode &b)
{
    return a.fourcc == b.fourcc && a.size == b.size && (a.fps <= 0 || b.fps <= 0 || std::abs(a.fps - b.fps) < 0.01);
}
}

ApplyReport Sparky::Camera::applyChoice(const CameraInfo &camera)
{
    ApplyReport report;
    if (camera.key.isEmpty()) {
        return report;
    }
    CameraChoice choice = loadChoice(camera.key);
    V4l2Camera device(camera.node.v4l2Path);
    if (!device.isOpen()) {
        // The camera is not there to be set (plugged out, held open elsewhere): not a saved choice that fails
        report.messages << V4l2Camera::explain({false, device.openError(), QStringLiteral("open")}, camera.node.description);
        return report;
    }
    // A camera PipeWire still lists can be going away or still starting: its device opens and does not answer (ENODEV, EIO).
    // Nothing is set and nothing is cleaned then; the unit tries again at its next pass (reached stays false).
    device.currentMode();
    if (device.lastError()) {
        report.messages << V4l2Camera::explain({false, device.lastError(), QStringLiteral("VIDIOC_G_FMT")}, camera.node.description);
        return report;
    }
    report.reached = true;
    const QString name = camera.node.description;
    // a frame left out belongs to the node that dropped it: a camera applied again (plugged in, a new session) starts without it
    clearProblem(problemKey(QStringLiteral("frame-dropped"), camera.key));
    const bool oldEntry = choice.exists && choice.version < StoreVersion;
    bool refused = false;
    bool cleaned = false;
    QList<quint32> stillInactive;
    QList<quint32> atDefault; // an old entry's value equal to what the camera holds as its default: 0.1.3 never saves one

    QSet<quint32> layout;
    for (const Control &c : device.controls()) {
        if (c.flags & V4L2_CTRL_FLAG_MODIFY_LAYOUT) {
            layout.insert(c.id);
        }
    }
    QList<QPair<quint32, qint64>> layoutValues;
    QList<QPair<quint32, qint64>> values;
    for (auto it = choice.controls.cbegin(); it != choice.controls.cend(); ++it) {
        (layout.contains(it.key()) ? layoutValues : values).append({it.key(), it.value()});
    }

    const auto handle = [&](const QList<V4l2Camera::SetOutcome> &outcomes) {
        for (const V4l2Camera::SetOutcome &o : outcomes) {
            const QString controlName = o.control ? o.control->name : choice.controlNames.value(o.id, QString::number(o.id));
            const QString key = problemKey(QStringLiteral("control-%1").arg(o.id), camera.key);
            switch (o.state) {
            case V4l2Camera::SetOutcome::Applied:
                ++report.applied;
                clearProblem(key);
                if (oldEntry && o.control && choice.controls.value(o.id) == effectiveDefault(*o.control)) {
                    atDefault.append(o.id);
                }
                break;
            case V4l2Camera::SetOutcome::Refused: {
                refused = true;
                const QString why = V4l2Camera::explain(o.result, name);
                report.messages << i18n("%1: the saved value of %2 was not applied. ", name, controlName) + why;
                keepProblem(key, QStringLiteral("LOCAL3"), {name, controlName, why});
                break;
            }
            case V4l2Camera::SetOutcome::Missing:
                report.messages << i18n("%1: the camera no longer lists the control %2.", name, controlName);
                keepProblem(key, QStringLiteral("LOCAL4"), {name, controlName});
                break;
            case V4l2Camera::SetOutcome::NotSetting:
                // the camera says this control is not a setting (a movement, an action, read-only, without a range...): never kept
                clearProblem(key);
                report.log << QStringLiteral("camera %1: removed the saved value %2 of %3: not a setting: %4")
                                  .arg(camera.node.name)
                                  .arg(choice.controls.value(o.id))
                                  .arg(controlName, keepWords(keepRule(*o.control)));
                choice.controls.remove(o.id);
                choice.controlNames.remove(o.id);
                cleaned = true;
                break;
            case V4l2Camera::SetOutcome::Inactive:
                // waiting for its governing control: not a failure (an earlier version may have kept a problem for it)
                clearProblem(key);
                stillInactive.append(o.id);
                break;
            }
        }
    };

    handle(device.setControls(layoutValues));
    const QString formatKey = problemKey(QStringLiteral("format"), camera.key);
    if (choice.hasMode) {
        const Result r = device.setMode(choice.mode);
        if (r.ok) {
            ++report.applied;
            clearProblem(formatKey);
        } else {
            refused = true;
            const QString why = V4l2Camera::explain(r, name);
            report.messages << i18n("%1: the saved size and format were not applied. ", name) + why;
            keepProblem(formatKey, QStringLiteral("LOCAL2"), {name, why});
        }
    } else {
        // Nobody chose a mode for this camera: it starts at its best one (ORDER 682). The person chose nothing, so a camera that
        // cannot take it now (another program streams with a mode of its own) is a line in the journal, not a problem.
        const BestModeChoice best = bestModeFor(device);
        if (!best.mode) {
            report.log << QStringLiteral("camera %1: no best mode: %2").arg(camera.node.name, best.note);
        } else if (!sameMode(device.currentMode(), *best.mode)) {
            const Result r = device.setMode(*best.mode);
            report.log << (r.ok ? QStringLiteral("camera %1: best mode %2%3").arg(camera.node.name, modeText(*best.mode),
                                                                                  best.allowedFormats.isEmpty() ? QString() : QStringLiteral(" (this machine: %1 only)").arg(best.allowedFormats.join(QLatin1Char(','))))
                                : QStringLiteral("camera %1: the best mode %2 was not set: %3").arg(camera.node.name, modeText(*best.mode), V4l2Camera::explain(r, name)));
        }
    }
    handle(device.setControls(values));

    if (oldEntry) {
        if (refused) {
            report.log << QStringLiteral("camera %1: the entry written by an earlier version is cleaned at the next apply without a refusal").arg(camera.node.name);
        } else {
            // 0.1.0 to 0.1.2 saved every control whose reading differed from its default. An old value of a control that is inactive
            // now cannot be told apart: the person's own manual value (set while it was active: the A10's white balance temperature
            // 3000) or a reading the automatic mode moved (the iMac's 5537). It may be the person's choice, so it stays and waits, as
            // 0.1.3 keeps a value saved while the control was active (review of 2026-11-26). A value equal to what the camera holds
            // as its default is removed: 0.1.3 never saves one, and the camera holds it anyway.
            for (quint32 id : std::as_const(atDefault)) {
                report.log << QStringLiteral("camera %1: removed the saved value %2 of %3: equal to the camera's default")
                                  .arg(camera.node.name)
                                  .arg(choice.controls.value(id))
                                  .arg(choice.controlNames.value(id, QString::number(id)));
                choice.controls.remove(id);
                choice.controlNames.remove(id);
            }
            choice.version = StoreVersion;
            cleaned = true;
        }
    }
    for (quint32 id : std::as_const(stillInactive)) {
        report.log << QStringLiteral("camera %1: %2 is inactive now; its saved value %3 waits for it")
                          .arg(camera.node.name, choice.controlNames.value(id, QString::number(id)))
                          .arg(choice.controls.value(id));
    }
    if (cleaned && choice.exists) {
        const QString e = saveChoice(camera.key, choice);
        if (!e.isEmpty()) {
            report.messages << e;
        }
    }
    return report;
}

QStringList Sparky::Camera::applyWaiting(V4l2Camera &device, const CameraChoice &stored, const QSet<quint32> &wasInactive)
{
    QStringList log;
    QList<QPair<quint32, qint64>> values;
    for (auto it = stored.controls.cbegin(); it != stored.controls.cend(); ++it) {
        if (!wasInactive.contains(it.key())) {
            continue;
        }
        const std::optional<Control> c = device.control(it.key());
        if (c && isSetting(*c) && !c->inactive && (!c->valueKnown || c->value != it.value())) {
            values.append({it.key(), it.value()});
        }
    }
    for (const V4l2Camera::SetOutcome &o : device.setControls(values)) {
        const QString name = o.control ? o.control->name : stored.controlNames.value(o.id, QString::number(o.id));
        if (o.state == V4l2Camera::SetOutcome::Applied) {
            log << QStringLiteral("%1 is active again: its saved value %2 is set").arg(name).arg(stored.controls.value(o.id));
        } else if (o.state == V4l2Camera::SetOutcome::Refused) {
            log << QStringLiteral("%1 is active again: its saved value %2 was refused: %3").arg(name).arg(stored.controls.value(o.id)).arg(o.result.error);
        }
    }
    return log;
}

CameraChoice Sparky::Camera::choiceFromDevice(V4l2Camera &device, const CameraChoice &stored, bool withMode)
{
    CameraChoice c = stored;
    if (withMode) {
        c.hasMode = true;
        c.mode = device.currentMode();
    }
    c.controls.clear();
    c.controlNames.clear();
    for (const Control &ctl : device.controls()) {
        if (!isSetting(ctl)) {
            continue;
        }
        if (ctl.inactive || ctl.grabbed || !ctl.valueKnown) {
            // not changeable by the person now: what the camera reports is not their setting; keep the one saved while it was
            if (stored.version >= StoreVersion && stored.controls.contains(ctl.id)) {
                c.controls.insert(ctl.id, stored.controls.value(ctl.id));
                c.controlNames.insert(ctl.id, ctl.name);
            }
            continue;
        }
        if (ctl.value != effectiveDefault(ctl)) {
            c.controls.insert(ctl.id, ctl.value);
            c.controlNames.insert(ctl.id, ctl.name);
        }
    }
    c.version = StoreVersion;
    return c;
}

QString Sparky::Camera::usbIdOf(const QString &v4l2Path)
{
    // /sys/class/video4linux/videoN/device is the USB interface; its parent is the USB device with idVendor and idProduct.
    // SPARKY_STEREO_CAMERA_SYSFS replaces /sys for the rig's virtual cameras.
    const QString root = qEnvironmentVariable("SPARKY_STEREO_CAMERA_SYSFS", QStringLiteral("/sys"));
    const QString device = QFileInfo(root + QStringLiteral("/class/video4linux/") + QFileInfo(v4l2Path).fileName() + QStringLiteral("/device")).canonicalFilePath();
    if (device.isEmpty()) {
        return {};
    }
    const QString usb = QFileInfo(device).absolutePath();
    QFile vendor(usb + QStringLiteral("/idVendor"));
    QFile product(usb + QStringLiteral("/idProduct"));
    if (!vendor.open(QIODevice::ReadOnly) || !product.open(QIODevice::ReadOnly)) {
        return {};
    }
    return QString::fromLatin1(vendor.readAll().trimmed()).toLower() + QLatin1Char(':') + QString::fromLatin1(product.readAll().trimmed()).toLower();
}

QJsonArray Sparky::Camera::knownMachineReferences()
{
    QProcess p;
    p.start(QStringLiteral("sparky-stereo-known-machines"), {QStringLiteral("--list")});
    if (!p.waitForStarted(2000) || !p.waitForFinished(5000) || p.exitCode() != 0) {
        return {};
    }
    QJsonArray references;
    const QJsonObject doc = QJsonDocument::fromJson(p.readAllStandardOutput()).object();
    for (const QJsonValue &m : doc.value(QStringLiteral("matched")).toArray()) {
        for (const QJsonValue &r : m.toObject().value(QStringLiteral("references")).toArray()) {
            references.append(r);
        }
    }
    return references;
}

QStringList Sparky::Camera::machineFormatsFor(const QJsonArray &references, const QString &usbId)
{
    QStringList formats;
    if (usbId.isEmpty()) {
        return formats;
    }
    for (const QJsonValue &v : references) {
        const QJsonObject r = v.toObject();
        if (r.value(QStringLiteral("owner")).toString() != QLatin1String("sparky-stereo-camera")
            || r.value(QStringLiteral("camera")).toString().toLower() != usbId) {
            continue;
        }
        for (const QJsonValue &f : r.value(QStringLiteral("formats")).toArray()) {
            if (f.isString() && !formats.contains(f.toString())) {
                formats << f.toString();
            }
        }
    }
    return formats;
}

BestModeChoice Sparky::Camera::bestModeFor(V4l2Camera &device)
{
    BestModeChoice choice;
    choice.allowedFormats = machineFormatsFor(knownMachineReferences(), usbIdOf(device.path()));
    const QList<ModeCandidate> candidates = device.modeCandidates();
    choice.mode = bestMode(candidates, choice.allowedFormats);
    if (!choice.mode) {
        choice.note = candidates.isEmpty() ? QStringLiteral("the camera lists no mode")
                                           : QStringLiteral("this machine's table names formats the camera does not offer (%1); the camera keeps its own mode")
                                                 .arg(choice.allowedFormats.join(QLatin1Char(',')));
    }
    return choice;
}

QStringList Sparky::Camera::knownMachineNotes()
{
    // sparky-stereo-hardware's table: the references of the machine matched here that name a camera (a kernel quirk
    // for its USB transfers, say). The table's text is English; the page says it in the person's language.
    QStringList notes;
    for (const QJsonValue &r : knownMachineReferences()) {
        const QString id = r.toObject().value(QStringLiteral("id")).toString();
        if (id.startsWith(QLatin1String("uvc-"))) {
            notes << i18n("This computer's built-in camera has a known fault in how it sends pictures over USB. The system's kernel corrects it, so nothing needs to be done here.");
        }
    }
    notes.removeDuplicates();
    return notes;
}

QStringList Sparky::Camera::restoreSessionMode(const CameraInfo &camera)
{
    QStringList log;
    if (camera.key.isEmpty()) {
        return log;
    }
    V4l2Camera device(camera.node.v4l2Path);
    if (!device.isOpen()) {
        return {QStringLiteral("camera %1: released; its device did not open: %2").arg(camera.node.name).arg(device.openError())};
    }
    const CameraChoice choice = loadChoice(camera.key);
    std::optional<Mode> mode;
    QString which;
    if (choice.hasMode) {
        mode = choice.mode;
        which = QStringLiteral("the saved mode");
    } else {
        const BestModeChoice best = bestModeFor(device);
        mode = best.mode;
        which = QStringLiteral("the best mode");
        if (!mode) {
            return {QStringLiteral("camera %1: released; no best mode: %2").arg(camera.node.name, best.note)};
        }
    }
    const Mode now = device.currentMode();
    if (device.lastError()) {
        return {QStringLiteral("camera %1: released; its mode could not be read: %2").arg(camera.node.name).arg(device.lastError())};
    }
    if (sameMode(now, *mode)) {
        return log;
    }
    const Result r = device.setMode(*mode);
    log << (r.ok ? QStringLiteral("camera %1: released at %2; %3 %4 set again").arg(camera.node.name, modeText(now), which, modeText(*mode))
                 : QStringLiteral("camera %1: released at %2; %3 %4 was not set: %5")
                       .arg(camera.node.name, modeText(now), which, modeText(*mode), V4l2Camera::explain(r, camera.node.description)));
    return log;
}

namespace
{
// A program that opened the camera's device itself: its pid and name, read from /proc (the person's own processes only)
struct DirectUser {
    qint64 pid = 0;
    QString program;
};

QList<DirectUser> directUsers(const QString &devicePath, bool withSession = false)
{
    QList<DirectUser> users;
    const QString device = QFileInfo(devicePath).canonicalFilePath().isEmpty() ? devicePath : QFileInfo(devicePath).canonicalFilePath();
    const qint64 self = getpid();
    const QStringList pids = QDir(QStringLiteral("/proc")).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &p : pids) {
        bool number = false;
        const qint64 pid = p.toLongLong(&number);
        if (!number || pid == self) {
            continue;
        }
        const QString fdDir = QStringLiteral("/proc/%1/fd").arg(p);
        bool holds = false;
        for (const QString &fd : QDir(fdDir).entryList(QDir::System | QDir::NoDotAndDotDot)) {
            const QString target = QFile::symLinkTarget(fdDir + QLatin1Char('/') + fd);
            if (target == device || target == devicePath) {
                holds = true;
                break;
            }
        }
        if (!holds) {
            continue;
        }
        QFile comm(QStringLiteral("/proc/%1/comm").arg(p));
        const QString name = comm.open(QIODevice::ReadOnly) ? QString::fromLocal8Bit(comm.readAll()).trimmed() : QString();
        // the daemon holds the device for its node, whose users are the links; WirePlumber only asks the device what it is
        if (!withSession && (name == QLatin1String("pipewire") || name == QLatin1String("wireplumber"))) {
            continue;
        }
        const QString exe = QFileInfo(QFile::symLinkTarget(QStringLiteral("/proc/%1/exe").arg(p))).fileName();
        users.append({pid, exe.isEmpty() ? name : exe});
    }
    return users;
}

// The V4L2 pixel format as PipeWire's raw format names it (spa/param/video/raw.h), for the formats a camera sends uncompressed
QString spaRawName(const QString &fourcc)
{
    static const QHash<QString, QString> names = {
        {QStringLiteral("YUYV"), QStringLiteral("YUY2")}, {QStringLiteral("UYVY"), QStringLiteral("UYVY")}, {QStringLiteral("YVYU"), QStringLiteral("YVYU")},
        {QStringLiteral("VYUY"), QStringLiteral("VYUY")}, {QStringLiteral("NV12"), QStringLiteral("NV12")}, {QStringLiteral("NV21"), QStringLiteral("NV21")},
        {QStringLiteral("NV16"), QStringLiteral("NV16")}, {QStringLiteral("YU12"), QStringLiteral("I420")}, {QStringLiteral("YV12"), QStringLiteral("YV12")},
        {QStringLiteral("GREY"), QStringLiteral("GRAY8")}, {QStringLiteral("Y16 "), QStringLiteral("GRAY16_LE")}, {QStringLiteral("RGB3"), QStringLiteral("RGB")},
        {QStringLiteral("BGR3"), QStringLiteral("BGR")}, {QStringLiteral("RGBP"), QStringLiteral("RGB16")}, {QStringLiteral("BGR4"), QStringLiteral("BGRx")}};
    return names.value(fourcc);
}

// The compressed formats as PipeWire's media subtypes name them
QString spaSubtype(const QString &fourcc)
{
    static const QHash<QString, QString> names = {{QStringLiteral("MJPG"), QStringLiteral("mjpg")}, {QStringLiteral("JPEG"), QStringLiteral("mjpg")},
                                                  {QStringLiteral("H264"), QStringLiteral("h264")}, {QStringLiteral("HEVC"), QStringLiteral("h265")},
                                                  {QStringLiteral("VP80"), QStringLiteral("vp8")}, {QStringLiteral("VP90"), QStringLiteral("vp9")}};
    return names.value(fourcc);
}

// Whether a program whose port lists these formats can take the mode's format; unknown names count as taken
bool takesMode(const QStringList &takes, const Mode &mode)
{
    const QString subtype = spaSubtype(mode.fourcc);
    if (!subtype.isEmpty()) {
        return takes.contains(subtype);
    }
    const QString raw = spaRawName(mode.fourcc);
    return takes.contains(QStringLiteral("raw")) || (raw.isEmpty() ? std::any_of(takes.cbegin(), takes.cend(), [](const QString &t) {
                                                                        return t.startsWith(QLatin1String("raw:"));
                                                                    })
                                                                   : takes.contains(QStringLiteral("raw:") + raw));
}

QString takesWords(const QStringList &takes)
{
    QStringList words;
    for (const QString &t : takes) {
        const QString w = t.startsWith(QLatin1String("raw")) ? i18n("uncompressed video")
            : t == QLatin1String("mjpg")                       ? i18n("Motion-JPEG")
            : t == QLatin1String("h264")                       ? QStringLiteral("H.264")
            : t == QLatin1String("h265")                       ? QStringLiteral("H.265")
                                                               : t;
        if (!words.contains(w)) {
            words << w;
        }
    }
    return words.join(QStringLiteral(", "));
}

QString modeWords(const Mode &m)
{
    return i18nc("a camera's mode: format, width, height, frame rate", "%1 %2×%3 at %4 frames a second", m.fourcc == QLatin1String("MJPG") ? i18n("Motion-JPEG") : m.fourcc.trimmed(),
                 // a size is not a quantity: no group separator in any language (2592, never 2.592)
                 QString::number(m.size.width), QString::number(m.size.height), QString::number(m.fps, 'g', 4));
}
}

bool Sparky::Camera::deviceHeld(const QString &v4l2Path)
{
    return !directUsers(v4l2Path).isEmpty();
}

bool Sparky::Camera::deviceOpenAnywhere(const QString &v4l2Path)
{
    return !directUsers(v4l2Path, true).isEmpty();
}

QString Sparky::Camera::frameDroppedSentence(const CameraInfo &camera)
{
    if (camera.node.frameDropped.isEmpty()) {
        return {};
    }
    return i18n("%1: the camera sent a picture larger than expected, and it was left out.", camera.node.description);
}

QStringList Sparky::Camera::keepFrameDropped(const CameraInfo &camera)
{
    if (camera.node.frameDropped.isEmpty() || camera.key.isEmpty()) {
        return {};
    }
    keepProblem(problemKey(QStringLiteral("frame-dropped"), camera.key), QStringLiteral("LOCAL5"), {camera.node.description});
    return {QStringLiteral("camera %1: PipeWire's converter left out a frame larger than its buffer (%2); kept as a problem")
                .arg(camera.node.name, camera.node.frameDropped)};
}

QStringList Sparky::Camera::useLines(const CameraInfo &camera)
{
    if (camera.node.v4l2Path.isEmpty()) {
        return {};
    }
    struct User {
        QString program;
        bool direct = false;
        bool formatsKnown = false;
        QStringList takes;
        QString negotiated;
    };
    QList<User> users;
    QSet<qint64> pids;
    const qint64 self = getpid();
    for (const NodeUser &u : camera.node.users) {
        if (u.pid == self) {
            continue; // the page's own preview
        }
        pids.insert(u.pid);
        users.append({u.program, false, u.formatsKnown, u.takes, u.negotiated});
    }
    for (const DirectUser &d : directUsers(camera.node.v4l2Path)) {
        if (!pids.contains(d.pid)) {
            users.append({d.program, true, false, {}, {}});
        }
    }
    if (users.isEmpty()) {
        return {};
    }
    const QString name = camera.node.description;
    V4l2Camera device(camera.node.v4l2Path);
    std::optional<Mode> now;
    std::optional<Mode> session;
    if (device.isOpen()) {
        const Mode m = device.currentMode();
        if (!device.lastError()) {
            now = m;
        }
        const CameraChoice choice = camera.key.isEmpty() ? CameraChoice() : loadChoice(camera.key);
        session = choice.hasMode ? std::optional<Mode>(choice.mode) : bestModeFor(device).mode;
    }
    QStringList lines;
    for (const User &u : std::as_const(users)) {
        // PipeWire's converter decodes the camera's compressed mode for a program that takes uncompressed video (row 682)
        const bool decoded = now && !u.direct && u.negotiated == QLatin1String("raw") && !spaSubtype(now->fourcc).isEmpty();
        // the camera was made without the converter: a program that takes only uncompressed video cannot follow a compressed mode
        const QString noConverter = !camera.node.converterError.isEmpty() && session && !spaSubtype(session->fourcc).isEmpty()
                && u.formatsKnown && !takesMode(u.takes, *session)
            ? QLatin1Char(' ') + i18n("The converter that would decode the camera's mode for it did not start; WirePlumber's log says why.")
            : QString();
        if (!now) {
            lines << i18n("%1 is in use by %2.", name, u.program);
        } else if (decoded && (!session || sameMode(*now, *session))) {
            lines << i18n("%1 is in use by %2 at %3, decoded for it into uncompressed video.", name, u.program, modeWords(*now));
        } else if (!session || sameMode(*now, *session)) {
            lines << i18n("%1 is in use by %2 at %3.", name, u.program, modeWords(*now));
        } else if (u.direct) {
            lines << i18n("%1 is in use by %2 at %3, not at the mode set for it, %4: the program opened the camera itself and set this mode.", name, u.program,
                          modeWords(*now), modeWords(*session));
        } else if (u.formatsKnown && !takesMode(u.takes, *session)) {
            lines << i18n("%1 is in use by %2 at %3, not at the mode set for it, %4: the program takes only %5.", name, u.program, modeWords(*now),
                          modeWords(*session), takesWords(u.takes))
                    + noConverter;
        } else if (u.formatsKnown) {
            lines << i18n("%1 is in use by %2 at %3, not at the mode set for it, %4: the program asked for a mode of its own.", name, u.program,
                          modeWords(*now), modeWords(*session));
        } else {
            lines << i18n("%1 is in use by %2 at %3, not at the mode set for it, %4.", name, u.program, modeWords(*now), modeWords(*session));
        }
    }
    return lines;
}
