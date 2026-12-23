/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
// The home's head pose rows: the plugin's own HeadPose on its own socket, fed the records KRdp's HeadsetPoseConsumer
// writes (160 bytes, "SDVR", ABI 1), with the clock the home and KRdp use (CLOCK_BOOTTIME).
//   headpose-rows time: the protocol page's time rule (skill 3d-to-vr, references/tracked-view-of-desktop-windows.md):
//     captures 1, 10 and 49 ms ahead of now within an uncertainty of 50 ms are tracked; the controls around them.
//   headpose-rows message SCHEDULE: drops of the pose stream on a schedule, with the real problems engine; every keep
//     and clear of "the pose stopped" is printed with its time, for the run script to set beside the notifications.
#include "headpose.h"
#include "poserule.h"

#include <QCoreApplication>
#include <QDeadlineTimer>
#include <QTemporaryDir>

#include <cstdio>
#include <cstring>
#include <ctime>
#include <functional>
#include <memory>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

namespace
{
quint64 bootNs()
{
    timespec ts{};
    clock_gettime(CLOCK_BOOTTIME, &ts);
    return quint64(ts.tv_sec) * 1'000'000'000ull + quint64(ts.tv_nsec);
}

void pump(int ms, const std::function<bool()> &done = {})
{
    QDeadlineTimer deadline(ms);
    while (!deadline.hasExpired() && !(done && done())) {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 5);
        usleep(1000);
    }
}

// The phone's side of the socket, as KRdp writes it (server/HeadsetPoseConsumer.cpp)
struct Phone {
    int fd = -1;
    ~Phone()
    {
        if (fd >= 0) {
            close(fd);
        }
    }
    bool open(const QString &path)
    {
        fd = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0);
        sockaddr_un address{};
        address.sun_family = AF_UNIX;
        const QByteArray bytes = path.toLocal8Bit();
        std::memcpy(address.sun_path, bytes.constData(), bytes.size());
        return ::connect(fd, reinterpret_cast<sockaddr *>(&address), sizeof(address)) == 0;
    }
    bool send(quint16 kind, quint64 capture = 0, quint64 uncertainty = 0)
    {
        unsigned char b[160] = {};
        auto put = [&](int offset, quint64 value, int width) {
            for (int i = 0; i < width; ++i) {
                b[offset + i] = (value >> (8 * i)) & 255;
            }
        };
        std::memcpy(b, "SDVR", 4);
        put(4, 1, 2);
        put(6, kind, 2);
        for (int i = 8; i < 72; ++i) {
            b[i] = i; // the four identities, none zero
        }
        if (kind == 1) {
            put(72, capture, 8);
            put(80, capture, 8);
            put(88, uncertainty, 8);
            put(96, 1, 8);
            const double w = 1.0;
            quint64 bits;
            std::memcpy(&bits, &w, 8);
            put(128, bits, 8); // x, y, z 0, w 1
            put(144, 1, 4);
        }
        return ::send(fd, b, sizeof(b), MSG_NOSIGNAL) == ssize_t(sizeof(b));
    }
};

int failures = 0;
void row(bool ok, const QString &what)
{
    std::printf("%s %s\n", ok ? "PASS" : "FAIL", qPrintable(what));
    std::fflush(stdout);
    failures += ok ? 0 : 1;
}

// One pose offsetNs from now (positive: ahead of now) to a freshly registered home: the state it gives
QString timeRow(qint64 offsetNs, quint64 uncertaintyNs)
{
    QTemporaryDir runtime(QStringLiteral("/tmp/hp-XXXXXX"));
    qputenv("XDG_RUNTIME_DIR", runtime.path().toLocal8Bit());
    HeadPose pose;
    pose.setActive(true);
    Phone phone;
    if (!phone.open(pose.socketPath())) {
        return QStringLiteral("(the rig could not connect to %1)").arg(pose.socketPath());
    }
    pump(1000, [&] {
        return pose.state().startsWith(QLatin1String("phone connected"));
    });
    phone.send(0);
    pump(1000, [&] {
        return pose.registered();
    });
    const QString waiting = pose.state();
    phone.send(1, quint64(qint64(bootNs()) + offsetNs), uncertaintyNs);
    pump(1000, [&] {
        return pose.state() != waiting;
    });
    const QString state = pose.state();
    pose.setActive(false);
    return state;
}

int timeRows()
{
    qputenv("VRH_NO_PROBLEMS", "1"); // no record: these rows are about the time rule alone
    for (const int aheadMs : {1, 10, 49}) {
        const QString state = timeRow(qint64(aheadMs) * 1'000'000, 50'000'000);
        row(state == QLatin1String("tracking"),
            QStringLiteral("a capture %1 ms ahead of now, uncertain by 50 ms, is tracked as a pose of age zero (state: %2)").arg(aheadMs).arg(state));
    }
    QString state = timeRow(0, 50'000'000);
    row(state == QLatin1String("tracking"), QStringLiteral("control: a capture at now is tracked (state: %1)").arg(state));
    state = timeRow(51'000'000, 50'000'000);
    row(state.startsWith(QLatin1String("a pose from the future")),
        QStringLiteral("control: 51 ms ahead with 50 ms of uncertainty is refused as from the future (state: %1)").arg(state));
    state = timeRow(10'000'000, 9'000'000);
    row(state.startsWith(QLatin1String("a pose from the future")),
        QStringLiteral("control: 10 ms ahead with 9 ms of uncertainty is refused as from the future (state: %1)").arg(state));
    state = timeRow(-90'000'000, 50'000'000);
    row(state == QLatin1String("tracking"), QStringLiteral("control: a capture 90 ms old is tracked (state: %1)").arg(state));
    state = timeRow(-110'000'000, 50'000'000);
    row(state.startsWith(QLatin1String("a pose 11")) && state.contains(QLatin1String(" ms old")),
        QStringLiteral("control: a capture 110 ms old is refused as too old (state: %1)").arg(state));
    state = timeRow(0, 50'000'001);
    row(state.startsWith(QLatin1String("a pose whose time is uncertain by 50")),
        QStringLiteral("control: uncertain by 50.000001 ms is refused (state: %1)").arg(state));
    // Row 1301 c4: the figure of a refusal above a limit is never the limit itself ("uncertain by 50 ms" beside "at most 50 ms")
    row(state == QLatin1String("a pose whose time is uncertain by 50.000001 ms; the head holds its last orientation"),
        QStringLiteral("the journal says 50.000001 ms, not the limit's own figure (state: %1)").arg(state));
#ifdef POSERULE_MS_ABOVE
    // the edges a live socket cannot hit to the nanosecond, on the very functions the journal's lines use
    const auto ahead = [](std::uint64_t aheadNs, std::uint64_t uncertaintyNs) {
        const int decimals = PoseRule::decimalsAbove(aheadNs, uncertaintyNs);
        return QStringLiteral("%1 ms ahead, uncertain by %2 ms").arg(QString::fromStdString(PoseRule::msCut(aheadNs, decimals)),
                                                                     QString::fromStdString(PoseRule::msCut(uncertaintyNs, decimals)));
    };
    const QString a1 = ahead(9'000'001, 9'000'000), a2 = ahead(10'000'001, 9'999'999), a3 = ahead(51'234'567, 50'000'000);
    row(a1 == QLatin1String("9.000001 ms ahead, uncertain by 9.000000 ms") && a2 == QLatin1String("10.0 ms ahead, uncertain by 9.9 ms")
            && a3 == QLatin1String("51.2 ms ahead, uncertain by 50.0 ms"),
        QStringLiteral("from the future, 1 ns more than its uncertainty and two others: \"%1\", \"%2\", \"%3\"").arg(a1, a2, a3));
    const std::string o1 = PoseRule::msAbove(100'000'001, PoseRule::MaxAgeNs), o2 = PoseRule::msAbove(123'456'789, PoseRule::MaxAgeNs),
                      u1 = PoseRule::msAbove(50'040'000, PoseRule::MaxUncertaintyNs), u2 = PoseRule::msAbove(61'250'000, PoseRule::MaxUncertaintyNs);
    row(o1 == "100.000001" && o2 == "123.4" && u1 == "50.04" && u2 == "61.2",
        QStringLiteral("too old and uncertain: %1, %2 ms old; uncertain by %3, %4 ms").arg(QString::fromStdString(o1), QString::fromStdString(o2),
                                                                                            QString::fromStdString(u1), QString::fromStdString(u2)));
#endif
    std::printf("%s: %d failing row(s)\n", failures ? "FAIL" : "PASS", failures);
    return failures ? 1 : 0;
}

// A schedule of the phone's stream: [from, to) seconds from the registration in which poses are sent at 50 Hz
struct Span {
    double from, to;
};

int messageRows(const QString &schedule)
{
    QList<Span> sending;
    double end = 0;
    if (schedule == QLatin1String("three-drops")) {
        // three drops of 1.5 s inside 20 s; then 40 s of tracking and a drop; then 61 s of tracking and a drop
        sending = {{0, 3}, {4.5, 7.5}, {9, 12}, {13.5, 53.5}, {55, 116}, {117.5, 121}};
        end = 121; // poses until the end, so the end makes no stop of its own
    } else if (schedule == QLatin1String("late-first-pose")) {
        // the first pose 1.1 s after the registration (the station's try of 2026-12-20, 00:33:10), then a drop of 1.5 s
        sending = {{1.1, 4}, {5.5, 8}};
        end = 8;
    } else if (schedule == QLatin1String("stood-400")) {
        // row 1301 c4: a drop whose record stands about 400 ms (kept 1 s after the last pose, at about 4.0 s, cleared when
        // poses return at 4.42 s), then a real stop of 1.5 s (8 to 9.5 s)
        sending = {{0, 3}, {4.42, 8}, {9.5, 12}};
        end = 12;
    // Row 1308, continuation 5 of row 1301: a stop is told when it has lasted 1.5 s; these stops are 1.3 s or 2.0 s long
    // (and 1.6 s and 10 s), never 1.5 s, so no row sits on that boundary
    } else if (schedule == QLatin1String("five-stops-2s")) {
        // stops of 2.0 s at 3, 7.5 and 12 s; 40 s of tracking and a stop; 61 s of tracking and a stop; poses to the end
        sending = {{0, 3}, {5, 7.5}, {9.5, 12}, {14, 54}, {56, 117}, {119, 125}};
        end = 125;
    } else if (schedule == QLatin1String("late-first-pose-2s")) {
        // the first pose 1.1 s after the registration, then a stop of 2.0 s at 4 s
        sending = {{1.1, 4}, {6, 12}};
        end = 12;
    } else if (schedule == QLatin1String("short-then-2s")) {
        // a stop of 1.3 s at 4 s, then a stop of 2.0 s at 8 s
        sending = {{0, 4}, {5.3, 8}, {10, 16}};
        end = 16;
    } else if (schedule == QLatin1String("stop-1.6s")) {
        // one stop of 1.6 s at 3 s
        sending = {{0, 3}, {4.6, 12}};
        end = 12;
    } else if (schedule == QLatin1String("stop-10s")) {
        // one stop of 10 s at 3 s
        sending = {{0, 3}, {13, 16}};
        end = 16;
    } else if (schedule == QLatin1String("five-stops-1.3s")) {
        // five stops of 1.3 s, 2.7 s of tracking between them
        sending = {{0, 3}, {4.3, 7}, {8.3, 11}, {12.3, 15}, {16.3, 19}, {20.3, 23}};
        end = 23;
    } else {
        std::fprintf(stderr, "headpose-rows: unknown schedule %s\n", qPrintable(schedule));
        return 2;
    }
    HeadPose pose;
    pose.setActive(true);
    Phone phone;
    if (!phone.open(pose.socketPath())) {
        std::printf("FAIL the rig could not connect to %s\n", qPrintable(pose.socketPath()));
        return 2;
    }
    pump(1000, [&] {
        return pose.state().startsWith(QLatin1String("phone connected"));
    });
    phone.send(0);
    const quint64 start = bootNs();
    // t=0 on CLOCK_BOOTTIME, so the rig can place each notification the notifier showed on this schedule's time line
    std::printf("schedule %s: t=0 is CLOCK_BOOTTIME %llu ns\n", qPrintable(schedule), static_cast<unsigned long long>(start));
    std::fflush(stdout);
    pump(1000, [&] {
        return pose.registered();
    });
    std::printf("schedule %s: registered at t=%.3f s\n", qPrintable(schedule), (bootNs() - start) / 1e9);
    bool kept = pose.stopKept();
    int keeps = 0, clears = 0;
    QObject::connect(&pose, &HeadPose::stopKeptChanged, [&] {
        const bool now = pose.stopKept();
        if (now != kept) {
            kept = now;
            (now ? keeps : clears)++;
            std::printf("t=%.3f s: the record \"the pose stopped\" %s\n", (bootNs() - start) / 1e9, now ? "kept" : "cleared");
            std::fflush(stdout);
        }
    });
    quint64 nextPose = start;
    for (;;) {
        const quint64 now = bootNs();
        const double t = (now - start) / 1e9;
        if (t >= end) {
            break;
        }
        if (now >= nextPose) {
            nextPose += 20'000'000;
            for (const Span &s : sending) {
                if (t >= s.from && t < s.to) {
                    phone.send(1, now, 10'000'000);
                    break;
                }
            }
        }
        QCoreApplication::processEvents(QEventLoop::AllEvents, 2);
        usleep(1000);
    }
    std::printf("schedule %s: the record was kept %d time(s) and cleared %d time(s); the home's state at the end: %s\n", qPrintable(schedule), keeps,
                clears, qPrintable(pose.state()));
    pose.setActive(false);
    return 0;
}
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const QStringList args = app.arguments();
    if (args.size() >= 2 && args.at(1) == QLatin1String("time")) {
        return timeRows();
    }
    if (args.size() >= 3 && args.at(1) == QLatin1String("message")) {
        return messageRows(args.at(2));
    }
    std::fprintf(stderr, "usage: headpose-rows time | message three-drops|late-first-pose|stood-400|five-stops-2s|late-first-pose-2s|short-then-2s|stop-1.6s|stop-10s|five-stops-1.3s\n");
    return 2;
}
