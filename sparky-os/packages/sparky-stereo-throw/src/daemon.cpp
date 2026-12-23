// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
#include "daemon.h"

#include <KLocalizedString>
#include <KSharedConfig>
#include <KConfigGroup>

#include <QCollator>
#include <algorithm>
#include "castchannel.h"
#include "dlnasink.h"
#include "logging.h"

#include <QDBusConnection>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QTimer>

namespace Throw
{

namespace
{
constexpr int AskTimeoutMs = 5000;

QString json(const QJsonValue &value)
{
    return value.isArray() ? QString::fromUtf8(QJsonDocument(value.toArray()).toJson(QJsonDocument::Compact))
                           : QString::fromUtf8(QJsonDocument(value.toObject()).toJson(QJsonDocument::Compact));
}

QString hostFor(const Device &device)
{
    if (device.address.isNull()) {
        return device.host;
    }
    return device.address.protocol() == QAbstractSocket::IPv6Protocol ? QLatin1Char('[') + device.address.toString() + QLatin1Char(']')
                                                                      : device.address.toString();
}

// a DLNA television's row: H.264 at the modes its own Sink lists, never a row of Cast's device table (row 888,
// continuation 3, settled 5, finding 18: a Sony whose model name the Cast table lists got that row). A set that says
// nothing of its pictures gets 1920x1080 at 30 (continuation 2, settled), and its plan says so.
ModelRow dlnaRow(const Device &device, const QList<Mode> &listed, const QStringList &profiles)
{
    ModelRow row;
    row.model = device.model;
    row.video = true;
    row.known = true;
    CodecRow h264;
    h264.codec = QStringLiteral("h264");
    h264.modes = listed.isEmpty() ? QList<Mode>{Mode{QSize(1920, 1080), 30}} : listed;
    h264.defaultMode = h264.modes.first();
    row.source = listed.isEmpty() ? QStringLiteral("the television did not say which pictures it takes")
                                  : QStringLiteral("the television's Sink: ") + profiles.join(QStringLiteral(", "));
    row.codecs = {h264};
    return row;
}

// a DLNA television: H.264 in MPEG-TS, with the mode, the sound and the spelling of ONE entry of its Sink (continuation 3,
// settled 6; DlnaSink::read picks it); a choice of the person it cannot take, and a set that cannot take the desktop at
// all, are told with a whole sentence of their own, never replaced. A mode and a sound the person chose are taken only
// together from one entry (continuation 4, settled 5)
Plan dlnaPlan(const Device &device, const QString &chosenCodec, const QString &chosenMode, const QString &chosen, const QStringList &failed)
{
    const DlnaSink::Reading r = DlnaSink::read(device.sink, chosenMode, chosen);
    Plan plan;
    plan.dlna = true;
    plan.info = Codecs::info(QStringLiteral("h264"));
    plan.info.format = QStringLiteral("mpegts");
    if (device.sink.isEmpty() && device.sinkCompressed) {
        // it answered, in a form that was not asked for: not told as a set that said nothing
        plan.error = {QStringLiteral("@info a Throw cannot start; %1 the television's name"),
                      QStringLiteral("%1 answered in a compressed form this computer did not ask for and does not read, so the formats it plays are not known."),
                      {device.name}};
        return plan;
    }
    if (device.sink.isEmpty() && !device.sinkError.isEmpty()) {
        plan.error = {QStringLiteral("@info a Throw cannot start; %1 the television's name, %2 what went wrong"),
                      QStringLiteral("This computer could not read the list of formats from %1: %2."), {device.name, device.sinkError}};
        return plan;
    }
    switch (r.video) {
    case DlnaSink::Reading::Video::NoTransportStream:
        plan.error = {QStringLiteral("@info a Throw cannot start; %1 the television's name"),
                      QStringLiteral("%1 does not list an MPEG transport stream over HTTP among the formats it plays, so it cannot show the desktop."),
                      {device.name}};
        return plan;
    case DlnaSink::Reading::Video::OtherCodecOnly:
        plan.error = {QStringLiteral("@info a Throw cannot start; %1 the television's name, %2 the DLNA profile names it lists"),
                      QStringLiteral("%1 lists MPEG transport streams only with other video than H.264 (%2), so it cannot show the desktop."),
                      {device.name, r.otherProfiles.join(QStringLiteral(", "))}};
        return plan;
    case DlnaSink::Reading::Video::ProtectedOnly:
        plan.error = {QStringLiteral("@info a Throw cannot start; %1 the television's name, %2 the DLNA profile names it lists"),
                      QStringLiteral("%1 lists MPEG transport streams only with DTCP link protection (%2), an encrypted stream a Throw does not "
                                     "make, so it cannot show the desktop."),
                      {device.name, r.protectedProfiles.join(QStringLiteral(", "))}};
        return plan;
    case DlnaSink::Reading::Video::NotSaid:
        plan.notSaid.append({QStringLiteral("@info what a television did not say; %1 its name"),
                             QStringLiteral("%1 lists MPEG transport streams without saying which video it takes: H.264 is tried, and its answer is told."),
                             {device.name}});
        break;
    case DlnaSink::Reading::Video::H264:
        break;
    }
    if (!chosenCodec.isEmpty() && chosenCodec != QLatin1String("h264")) {
        // a choice kept from before the set was a television, or written by hand: told, not replaced; a codec id this program
        // does not know is named as it was written (the sentence never names an empty codec)
        const QString label = Codecs::info(chosenCodec).label.isEmpty() ? chosenCodec : Codecs::info(chosenCodec).label;
        plan.error = {QStringLiteral("@info a Throw cannot start as chosen; %1 the television's name, %2 a codec"),
                      QStringLiteral("The Throw to %1 cannot start as chosen: a television is thrown to in H.264 only, not in %2. Open Details and select Use H.264."),
                      {device.name, label}};
        return plan;
    }
    if (!chosenMode.isEmpty() && !chosen.isEmpty() && r.holds(chosenMode, QString()) && r.holds(QString(), chosen) && !r.holds(chosenMode, chosen)) {
        // both are listed, but by no one entry together: said so, never as a sound the set does not list (finding F)
        plan.error = {QStringLiteral("@info a Throw cannot start as chosen; %1 the television's name, %2 a picture size and rate, %3 a sound"),
                      QStringLiteral("The Throw to %1 cannot start as chosen: %1 does not take %2 together with %3 sound. Choose another mode or sound on its page."),
                      {device.name, chosenMode, Codecs::sound(chosen).label.isEmpty() ? chosen : Codecs::sound(chosen).label}};
        return plan;
    }
    const ModelRow row = dlnaRow(device, r.modes, r.profiles);
    if (!chosenMode.isEmpty() && !row.codecs.first().allows(Mode::parse(chosenMode))) {
        // the person's mode, which no entry of the set lists: said with the set's name and what to do, never replaced
        plan.error = {QStringLiteral("@info a Throw cannot start as chosen; %1 the television's name, %2 a picture size and rate"),
                      QStringLiteral("The Throw to %1 cannot start as chosen: %2 is not a mode %1 takes in H.264. Choose another mode on its page."),
                      {device.name, chosenMode}};
        return plan;
    }
    Plan made = Codecs::plan(row, QStringLiteral("h264"), chosenMode, QString(), {}, Codecs::encodable());
    made.dlna = true;
    made.info.format = QStringLiteral("mpegts");
    made.info.mime = r.mime;
    made.notSaid = plan.notSaid;
    if (!made.error.isEmpty()) {
        // H.264 this computer cannot encode: said, never replaced. The reason alone names no television and nothing to do,
        // and a television has no other codec to choose
        if (made.error.message == Codecs::missing(QStringLiteral("h264")).message) {
            made.error = {QStringLiteral("@info a Throw cannot start; %1 the television's name"),
                          QStringLiteral("The Throw to %1 cannot start: no H.264 encoder was found on this computer, and a television is sent H.264 "
                                         "only. Install system updates, log out and log in again, then try again. If the problem continues, report it to Sparky Stereo OS."),
                          {device.name}};
        }
        return made;
    }
    const bool soundNotSaid = r.sounds.isEmpty() && r.otherSounds.isEmpty();
    if (r.modes.isEmpty() && soundNotSaid) {
        made.notSaid.append({QStringLiteral("@info what a television did not say; %1 its name, %2 a picture size and rate"),
                             QStringLiteral("%1 said nothing about its formats, so it gets %2 with stereo AAC sound."), {device.name, made.mode.text()}});
    } else if (r.modes.isEmpty()) {
        made.notSaid.append({QStringLiteral("@info what a television did not say; %1 its name, %2 a picture size and rate"),
                             QStringLiteral("%1 did not say which picture sizes it takes, so it gets %2."), {device.name, made.mode.text()}});
    }
    // the sound: the person's choice when the set lists it, else the best the set lists (Codecs::sounds() order: stereo
    // before 5.1, nothing upmixed) that it did not refuse; where its profile names say nothing, stereo AAC, and that is said
    QStringList carried = r.sounds;
    if (carried.isEmpty() && !r.otherSounds.isEmpty()) {
        made.error = {QStringLiteral("@info a Throw cannot start; %1 the television's name, %2 sounds"),
                      QStringLiteral("%1 lists only sounds a Throw cannot carry in MPEG-TS: %2."), {device.name, r.otherSounds.join(QStringLiteral(", "))}};
        return made;
    }
    if (carried.isEmpty()) {
        carried = {QStringLiteral("aac")};
        if (!r.modes.isEmpty()) {
            made.notSaid.append({QStringLiteral("@info what a television did not say; %1 its name"),
                                 QStringLiteral("%1 did not say which sounds it plays, so it gets stereo AAC."), {device.name}});
        }
    }
    made.soundChoice = chosen;
    QString id;
    if (!chosen.isEmpty()) {
        if (!carried.contains(chosen)) {
            made.error = {QStringLiteral("@info a Throw cannot start as chosen; %1 the television's name, %2 a sound"),
                          QStringLiteral("The Throw to %1 cannot start as chosen: %1 does not list %2 sound among the formats it plays. Choose another sound on its page."),
                          {device.name, Codecs::sound(chosen).label.isEmpty() ? chosen : Codecs::sound(chosen).label}};
            made.info.audioCodec.clear();
            return made;
        }
        id = chosen;
    } else {
        for (const QString &c : std::as_const(carried)) {
            if (Codecs::sound(c).channels == 2 && !failed.contains(c)) {
                id = c;
                break;
            }
        }
        for (const QString &c : std::as_const(carried)) {
            if (id.isEmpty() && !failed.contains(c)) {
                id = c;
            }
        }
        if (id.isEmpty()) {
            id = carried.first();
        }
    }
    made.info.audioCodec = id;
    made.audioChannels = Codecs::sound(id).channels;
    made.dlnaSounds = r.allSounds.isEmpty() ? carried : r.allSounds; // what the person may choose from
    return made;
}

QJsonObject volumeOf(const QJsonObject &status)
{
    return status.value(QStringLiteral("volume")).toObject();
}
} // namespace

Daemon::Daemon(QObject *parent)
    : QObject(parent)
{
    connect(&m_discovery, &Discovery::deviceAdded, this, [this] {
        Q_EMIT DevicesChanged();
    });
    connect(&m_discovery, &Discovery::deviceRemoved, this, [this](const QString &id) {
        if (auto session = m_sessions.value(id)) {
            session->stop();
        }
        Q_EMIT DevicesChanged();
    });
    // DLNA televisions (row 888), on the same page and in the same list
    connect(&m_renderers, &Renderers::deviceAdded, this, [this] {
        Q_EMIT DevicesChanged();
    });
    connect(&m_renderers, &Renderers::deviceRemoved, this, [this](const QString &id, const QString &why) {
        if (auto session = m_sessions.value(id)) {
            session->gone(why);
        }
        Q_EMIT DevicesChanged();
    });
    connect(&m_renderers, &Renderers::goodbyeHeard, this, [this](const QString &id) {
        if (auto session = m_sessions.value(id)) {
            session->goodbyeHeard();
        }
    });
    connect(&m_renderers, &Renderers::moreThanListedChanged, this, [this] {
        Q_EMIT DevicesChanged();
    });
    connect(&m_renderers, &Renderers::networkChanged, this, [this] {
        Q_EMIT DevicesChanged();
    });
}

std::optional<Device> Daemon::findDevice(const QString &id) const
{
    if (auto device = m_discovery.device(id)) {
        return device;
    }
    return m_renderers.device(id);
}

bool Daemon::start()
{
    if (!m_table.error().isEmpty()) {
        qCWarning(THROW) << m_table.error();
    }
    auto bus = QDBusConnection::sessionBus();
    if (!bus.registerObject(QStringLiteral("/org/sparky/Throw"), this, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals)) {
        qCCritical(THROW) << "cannot register /org/sparky/Throw on the session bus";
        return false;
    }
    if (!bus.registerService(QStringLiteral("org.sparky.Throw"))) {
        qCCritical(THROW) << "org.sparky.Throw is already taken on the session bus:" << bus.lastError().message();
        return false;
    }
    if (!m_discovery.start()) {
        // without DNS-SD no device appears by itself: said in the log and on the page (Devices() is empty)
        qCWarning(THROW) << m_discovery.error();
    }
    if (!m_renderers.start()) {
        // without GUPnP's watch of the interfaces no television appears by itself: said in the log and by Searching()
        qCWarning(THROW) << "Televisions on the network cannot be searched:" << m_renderers.error();
    }
    return true;
}

namespace
{
KConfigGroup choiceGroup(const QString &id)
{
    return KSharedConfig::openConfig(QStringLiteral("sparky-stereo-throwrc"))->group(QStringLiteral("Device")).group(id);
}
QString words(const char *context, const QString &text)
{
    // the table's words in the person's language where the catalogue has them; a product's own name stays
    return text.isEmpty() ? text : ki18nc(context, text.toUtf8().constData()).toString();
}
} // namespace

ModelRow Daemon::rowFor(const Device &device) const
{
    if (device.dlna) {
        const DlnaSink::Reading r = DlnaSink::read(device.sink);
        return dlnaRow(device, r.allModes, r.profiles);
    }
    ModelRow row = m_table.row(device.model);
    if (device.group) {
        row.video = false;
    }
    return row;
}

QString Daemon::Searching()
{
    // whether devices can appear by themselves: DNS-SD for Cast devices, a network interface up for televisions
    return json(QJsonObject{
        {QStringLiteral("cast"), QJsonObject{{QStringLiteral("error"), m_discovery.error()}}},
        // moreThanListed: more televisions were announced than are listed (continuation 3, settled 4), so the page can say it
        {QStringLiteral("televisions"), QJsonObject{{QStringLiteral("error"), m_renderers.error()}, {QStringLiteral("networkUp"), m_renderers.networkUp()},
                                                    {QStringLiteral("moreThanListed"), m_renderers.moreThanListed()}}},
    });
}

Plan Daemon::planFor(const Device &device) const
{
    const ModelRow row = rowFor(device);
    const KConfigGroup group = choiceGroup(device.id);
    if (device.dlna) {
        return dlnaPlan(device, group.readEntry("Codec", QString()), group.readEntry("Mode", QString()), group.readEntry("Sound", QString()),
                        group.readEntry("SoundsFailed", QStringList()));
    }
    return Codecs::plan(row, group.readEntry("Codec", QString()), group.readEntry("Mode", QString()), group.readEntry("Sound", QString()),
                        group.readEntry("SoundsFailed", QStringList()), row.video ? Codecs::encodable() : QStringList());
}

QJsonObject Daemon::describe(const Device &device) const
{
    const ModelRow row = rowFor(device);
    const Plan plan = planFor(device);
    const KConfigGroup group = choiceGroup(device.id);
    const QStringList here = Codecs::encodable();
    QJsonArray codecs;
    for (const auto &c : row.codecs) {
        QJsonArray modes;
        for (const auto &m : c.modes) {
            modes.append(m.text());
        }
        const bool available = here.contains(c.codec);
        codecs.append(QJsonObject{
            {QStringLiteral("codec"), c.codec},
            {QStringLiteral("label"), Codecs::info(c.codec).label},
            {QStringLiteral("profile"), c.profile},
            {QStringLiteral("level"), c.level},
            {QStringLiteral("modes"), modes},
            {QStringLiteral("default"), c.defaultMode.text()},
            {QStringLiteral("available"), available},
            {QStringLiteral("missing"), available ? QString() : Codecs::missing(c.codec).translated()},
        });
    }
    const bool video = row.video && !device.group;
    // the sounds the stream's container carries, best first, with what this device did with each (kept by its identity)
    const QStringList played = group.readEntry("SoundsPlayed", QStringList());
    const QStringList failed = group.readEntry("SoundsFailed", QStringList());
    const KConfigGroup starts = group.group(QStringLiteral("SoundStart"));
    QJsonArray sounds;
    for (const QString &id : device.dlna && !plan.dlnaSounds.isEmpty() ? plan.dlnaSounds : Codecs::soundsFor(plan.info.format)) {
        const Sound s = Codecs::sound(id);
        sounds.append(QJsonObject{{QStringLiteral("id"), id}, {QStringLiteral("label"), Codecs::soundLabel(s)},
                                  {QStringLiteral("lossless"), s.lossless}, {QStringLiteral("channels"), s.channels},
                                  {QStringLiteral("played"), played.contains(id)}, {QStringLiteral("failed"), failed.contains(id)},
                                  {QStringLiteral("about"), Codecs::soundAbout(s)},
                                  {QStringLiteral("startSeconds"), starts.readEntry(id, -1.0)}});
    }
    Plan automatic = plan;
    if (!device.dlna) {
        Codecs::pickSound(automatic, QString(), failed);
    }
    const Sound autoSound = Codecs::sound(automatic.info.audioCodec);
    QJsonObject o{
        {QStringLiteral("id"), device.id},
        {QStringLiteral("name"), device.name},
        {QStringLiteral("model"), device.model},
        {QStringLiteral("generation"), words("@info a Cast model's generation, from the device table", row.generation)},
        {QStringLiteral("short"), words("@info a Cast model in a few words, from the device table", row.shortWords)},
        {QStringLiteral("known"), row.known},
        {QStringLiteral("video"), video},
        {QStringLiteral("group"), device.group},
        {QStringLiteral("host"), device.host},
        {QStringLiteral("address"), device.address.toString()},
        {QStringLiteral("port"), device.port},
        {QStringLiteral("codecs"), codecs},
        {QStringLiteral("choiceCodec"), group.readEntry("Codec", QString())},
        {QStringLiteral("choiceMode"), group.readEntry("Mode", QString())},
        {QStringLiteral("codec"), video ? plan.info.codec : QString()},
        {QStringLiteral("codecLabel"), video ? plan.info.label : QString()},
        {QStringLiteral("autoCodecLabel"), video ? Codecs::plan(row, QString(), QString()).info.label : QString()},
        {QStringLiteral("mode"), video && plan.mode.isValid() ? plan.mode.text() : QString()},
        {QStringLiteral("level"), video && row.codecRow(plan.info.codec) ? row.codecRow(plan.info.codec)->level : QString()},
        {QStringLiteral("container"), plan.info.format},
        {QStringLiteral("sound"), Codecs::soundWords(plan).translated()},
        {QStringLiteral("soundId"), plan.info.audioCodec},
        {QStringLiteral("choiceSound"), group.readEntry("Sound", QString())},
        {QStringLiteral("autoSoundLabel"), Codecs::soundLabel(autoSound)},
        // the sound a Throw now carries, in plain words, and how long this device took to start with it the last time
        {QStringLiteral("soundAbout"), plan.info.audioCodec.isEmpty() ? QString() : Codecs::soundAbout(Codecs::sound(plan.info.audioCodec))},
        {QStringLiteral("soundStart"), starts.readEntry(plan.info.audioCodec, -1.0)},
        {QStringLiteral("sounds"), sounds},
        {QStringLiteral("limited"), plan.limited.translated()},
        {QStringLiteral("planError"), plan.error.translated()},
        {QStringLiteral("state"), QStringLiteral("idle")},
        {QStringLiteral("kind"), device.dlna ? QStringLiteral("dlna") : QStringLiteral("cast")},
    };
    const QString chosenCodec = group.readEntry("Codec", QString());
    if (!device.dlna && video && !chosenCodec.isEmpty() && plan.error.message == Codecs::missing(chosenCodec).message) {
        // a codec chosen for this device that this computer cannot encode: its page says what to do, in the words the
        // Throw's own refusal uses (ThrowSession::start), never the reason alone
        o.insert(QStringLiteral("planError"),
                 Said{QStringLiteral("@info a Throw cannot start as chosen; %1 is the Cast device's name, %2 why"),
                      QStringLiteral("The Throw to %1 cannot start as chosen: %2. Choose another codec or mode on its page."),
                      {device.name, plan.error.translated()}}
                     .translated());
    }
    if (device.dlna && !plan.error.isEmpty()) {
        // a set that cannot be thrown to as things stand gets no container or sound shown: it would not get them
        // (continuation 3, finding 17)
        for (const char *key : {"container", "sound", "soundId", "soundAbout"}) {
            o.insert(QLatin1String(key), QString());
        }
        o.insert(QStringLiteral("soundStart"), -1.0);
    }
    if (device.dlna) {
        // what the person may choose: the modes and sounds that one entry holds together, and what Automatic gives with the
        // other choice kept (continuation 4, settled 5)
        const DlnaSink::Reading reading = DlnaSink::read(device.sink);
        const QString keptCodec = group.readEntry("Codec", QString());
        const QString keptMode = group.readEntry("Mode", QString());
        const QString keptSound = group.readEntry("Sound", QString());
        QJsonArray combinations;
        for (const auto &c : reading.combinations) {
            combinations.append(QJsonObject{{QStringLiteral("mode"), c.mode.text()}, {QStringLiteral("sound"), c.sound},
                                            {QStringLiteral("soundLabel"), Codecs::soundLabel(Codecs::sound(c.sound))},
                                            {QStringLiteral("soundSaid"), c.soundSaid}});
        }
        o.insert(QStringLiteral("combinations"), combinations);
        const Plan autoModePlan = dlnaPlan(device, QString(), QString(), keptSound, failed);
        const Plan autoSoundPlan = dlnaPlan(device, QString(), keptMode, QString(), failed);
        o.insert(QStringLiteral("autoMode"), autoModePlan.error.isEmpty() ? autoModePlan.mode.text() : QString());
        o.insert(QStringLiteral("autoSoundLabel"), autoSoundPlan.error.isEmpty() ? Codecs::soundLabel(Codecs::sound(autoSoundPlan.info.audioCodec)) : QString());
        o.insert(QStringLiteral("kindLabel"), i18nc("@info the kind of a device on the Throw page", "Television (DLNA)"));
        // a kept codec other than H.264 (from before the set was a television, or by hand): the page offers to clear it
        o.insert(QStringLiteral("codecNotH264"), !keptCodec.isEmpty() && keptCodec != QLatin1String("h264"));
        // the default is said where the set offers surround sound only with another picture: Automatic takes the largest
        // picture at the highest rate first (continuation 4, Design: both combinations are the person's; the order between
        // them is Daniel's)
        const Plan &best = plan;
        QJsonArray split;
        if (best.error.isEmpty()) {
            for (const QString &s : reading.allSounds) {
                if (reading.holds(best.mode.text(), s)) {
                    continue;
                }
                QStringList modes;
                for (const auto &c : reading.combinations) {
                    if (c.sound == s && !modes.contains(c.mode.text())) {
                        modes << c.mode.text();
                    }
                }
                const QString label = Codecs::soundLabel(Codecs::sound(s));
                if (!keptSound.isEmpty() || !keptMode.isEmpty()) {
                    split.append(i18nc("@info what a television gets with the person's settings; %1 its name, %2 a picture size and rate, %3 and %4 sounds, %5 picture sizes and rates",
                                       "With your settings, %1 gets %2 with %3 sound. It takes %4 sound only with %5.",
                                       device.name, best.mode.text(), Codecs::soundLabel(Codecs::sound(best.info.audioCodec)), label, modes.join(QStringLiteral(", "))));
                    continue;
                }
                split.append(Said{QStringLiteral("@info a sound a television takes only with other modes; %1 its name, %2 a sound, %3 modes, %4 the "
                                                 "mode Automatic gives, %5 the sound Automatic gives"),
                                  QStringLiteral("%1 takes %2 sound only with %3. Automatic takes the largest picture at the highest rate first, %4 with %5 "
                                                 "sound; choose %2 under Sound format to have it."),
                                  {device.name, label, modes.join(QStringLiteral(", ")), best.mode.text(),
                                   Codecs::soundLabel(Codecs::sound(best.info.audioCodec))}}
                                 .translated());
            }
        }
        if (split.isEmpty() && best.error.isEmpty() && (!keptSound.isEmpty() || !keptMode.isEmpty())) {
            split.append(i18nc("@info what a television gets with the person's settings; %1 its name, %2 a picture size and rate, %3 a sound", "With your settings, %1 gets %2 with %3 sound.",
                               device.name, best.mode.text(), Codecs::soundLabel(Codecs::sound(best.info.audioCodec))));
        }
        o.insert(QStringLiteral("split"), split);
        o.insert(QStringLiteral("manufacturer"), device.manufacturer);
        o.insert(QStringLiteral("sink"), QJsonArray::fromStringList(device.sink));
        o.insert(QStringLiteral("sinkError"), device.sinkError);
        o.insert(QStringLiteral("mime"), plan.error.isEmpty() ? plan.info.mime : QString());
        QJsonArray notSaid;
        for (const Said &said : plan.notSaid) {
            notSaid.append(said.translated());
        }
        o.insert(QStringLiteral("notSaid"), notSaid);
        o.insert(QStringLiteral("profiles"), QJsonArray::fromStringList(DlnaSink::read(device.sink).profiles));
    }
    if (const auto last = m_lastState.constFind(device.id); last != m_lastState.constEnd()) {
        o.insert(QStringLiteral("state"), last->first);
        o.insert(QStringLiteral("detail"), last->second);
        o.insert(QStringLiteral("said"), m_lastSaid.value(device.id));
    }
    if (auto session = m_sessions.value(device.id)) {
        o.insert(QStringLiteral("state"), session->state());
        o.insert(QStringLiteral("detail"), session->detail());
        // the sentence the person is told now (why it failed or ended, or a running Throw's warning), in their language
        o.insert(QStringLiteral("said"), session->said());
        o.insert(QStringLiteral("warning"), session->warning());
        if (session->plan().video) {
            o.insert(QStringLiteral("mode"), session->plan().mode.text());
            o.insert(QStringLiteral("codec"), session->plan().info.codec);
            o.insert(QStringLiteral("codecLabel"), session->plan().info.label);
            // which encoder makes the picture: KPipeWire takes the first of its order that opens, so it is read, never assumed
            o.insert(QStringLiteral("encoder"), session->encoder());
        }
        o.insert(QStringLiteral("sink"), session->sinkName());
        // the person paused the Throw on the television (its remote): the stream waits, and goes on live at PLAYING
        // (continuation 3, settled 2)
        o.insert(QStringLiteral("pausedOnTelevision"), session->pausedOnTelevision());
    }
    return o;
}

QString Daemon::SetChoice(const QString &id, const QString &codec, const QString &mode)
{
    const auto device = findDevice(id);
    if (!device) {
        return json(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 the identity asked for", "no device %1 has been found", id)}});
    }
    const ModelRow row = rowFor(*device);
    if (!codec.isEmpty() && !row.codecRow(codec)) {
        return json(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 the device's name, %2 a codec's short name", "%1 does not take %2", device->name, codec)}});
    }
    if (device->dlna && !mode.isEmpty()) {
        // a mode is taken only with a sound one entry holds together with it (continuation 4, settled 5)
        const QString keptSound = choiceGroup(id).readEntry("Sound", QString());
        if (!keptSound.isEmpty() && !DlnaSink::read(device->sink).holds(mode, keptSound)) {
            return json(QJsonObject{{QStringLiteral("error"),
                                     i18nc("@info a mode a television takes only with another sound; %1 its name, %2 a mode, %3 a sound",
                                           "%1 does not take %2 together with %3 sound. Choose Automatic under Sound format first.", device->name, mode,
                                           Codecs::soundLabel(Codecs::sound(keptSound)))}});
        }
    }
    if (!mode.isEmpty()) {
        const CodecRow *c = row.codecRow(codec.isEmpty() ? Codecs::plan(row, QString(), QString()).info.codec : codec);
        if (!c || !c->allows(Mode::parse(mode))) {
            return json(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 a picture size and rate, %2 the device's name", "%1 is not a mode %2 takes in that codec", mode, device->name)}});
        }
    }
    // kept per device, by its identity, as KWin keeps its network screen's 3D format by the same identity
    KConfigGroup group = choiceGroup(id);
    if (codec.isEmpty()) {
        group.deleteEntry("Codec");
    } else {
        group.writeEntry("Codec", codec);
    }
    if (mode.isEmpty()) {
        group.deleteEntry("Mode");
    } else {
        group.writeEntry("Mode", mode);
    }
    group.sync();
    Q_EMIT DevicesChanged();
    return json(describe(*device));
}

QString Daemon::SetSound(const QString &id, const QString &sound)
{
    const auto device = findDevice(id);
    if (!device) {
        return json(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 the identity asked for", "no device %1 has been found", id)}});
    }
    const Plan plan = planFor(*device);
    if (!sound.isEmpty() && !Codecs::soundsFor(plan.info.format).contains(sound)) {
        return json(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 a stream format's short name, %2 a sound's short name", "the %1 stream cannot carry %2", plan.info.format, sound)}});
    }
    if (device->dlna && !sound.isEmpty()) {
        // a sound is taken only where one entry holds it, and with the kept mode when there is one (continuation 4, settled 5)
        const DlnaSink::Reading reading = DlnaSink::read(device->sink);
        const QString keptMode = choiceGroup(id).readEntry("Mode", QString());
        if (!reading.holds(QString(), sound)) {
            return json(QJsonObject{{QStringLiteral("error"),
                                     i18nc("@info a sound a television does not list; %1 its name, %2 a sound", "%1 does not list %2 sound among the formats it plays.",
                                           device->name, Codecs::soundLabel(Codecs::sound(sound)))}});
        }
        if (!keptMode.isEmpty() && !reading.holds(keptMode, sound)) {
            return json(QJsonObject{{QStringLiteral("error"),
                                     i18nc("@info a sound a television takes only with another mode; %1 its name, %2 a sound, %3 a mode",
                                           "%1 takes %2 sound only with another mode than %3. Choose Automatic under Mode first.", device->name,
                                           Codecs::soundLabel(Codecs::sound(sound)), keptMode)}});
        }
    }
    // kept per device by its identity, with the codec and the mode
    KConfigGroup group = choiceGroup(id);
    if (sound.isEmpty()) {
        group.deleteEntry("Sound");
    } else {
        group.writeEntry("Sound", sound);
    }
    group.sync();
    Q_EMIT DevicesChanged();
    return json(describe(*device));
}

QString Daemon::Status(const QString &id)
{
    if (auto session = m_sessions.value(id)) {
        return json(session->status());
    }
    QJsonObject o{{QStringLiteral("state"), QStringLiteral("idle")}};
    if (const auto last = m_lastState.constFind(id); last != m_lastState.constEnd()) {
        o.insert(QStringLiteral("state"), last->first);
        o.insert(QStringLiteral("detail"), last->second);
    }
    return json(o);
}

QString Daemon::Devices()
{
    // by the names the devices give themselves, in the person's collation; the identity orders equal names
    auto devices = m_discovery.devices() + m_renderers.devices();
    QCollator collator;
    collator.setNumericMode(true);
    std::sort(devices.begin(), devices.end(), [&collator](const Device &a, const Device &b) {
        const int order = collator.compare(a.name, b.name);
        return order != 0 ? order < 0 : a.id < b.id;
    });
    QJsonArray list;
    for (const auto &device : devices) {
        list.append(describe(device));
    }
    return json(list);
}

QString Daemon::Throw(const QString &id)
{
    const auto device = findDevice(id);
    if (!device) {
        return i18nc("@info an answer of the Throw service; %1 the identity asked for", "no device %1 has been found", id);
    }
    if (auto session = m_sessions.value(id); session && (session->state() == QLatin1String("starting") || session->state() == QLatin1String("throwing"))) {
        return QString();
    }
    auto session = new ThrowSession(*device, rowFor(*device), planFor(*device), this);
    session->setRenderers(&m_renderers);
    m_sessions.insert(id, session);
    connect(session, &ThrowSession::stateChanged, this, [this, id, session](const QString &state, const QString &detail) {
        m_lastState.insert(id, {state, detail});
        m_lastSaid.insert(id, session->said());
        Q_EMIT StateChanged(id, state, detail);
        Q_EMIT DevicesChanged();
    });
    // what this device played, or did not start playing in time, kept by its identity: the next Throw's sound follows it
    connect(session, &ThrowSession::soundPlayed, this, [id](const QString &sound, double startSeconds) {
        KConfigGroup group = choiceGroup(id);
        // how long it took the device to start with this sound, the last time: the page says it in plain words
        if (startSeconds >= 0) {
            group.group(QStringLiteral("SoundStart")).writeEntry(sound, startSeconds);
        }
        QStringList played = group.readEntry("SoundsPlayed", QStringList());
        QStringList failed = group.readEntry("SoundsFailed", QStringList());
        if (!played.contains(sound)) {
            played.append(sound);
        }
        failed.removeAll(sound);
        group.writeEntry("SoundsPlayed", played);
        group.writeEntry("SoundsFailed", failed);
        group.sync();
    });
    connect(session, &ThrowSession::soundNotStarted, this, [id](const QString &sound) {
        KConfigGroup group = choiceGroup(id);
        QStringList failed = group.readEntry("SoundsFailed", QStringList());
        if (!failed.contains(sound)) {
            failed.append(sound);
        }
        group.writeEntry("SoundsFailed", failed);
        group.sync();
    });
    connect(session, &ThrowSession::finished, this, [this, id, session] {
        QTimer::singleShot(0, session, &QObject::deleteLater);
        Q_UNUSED(id)
    });
    session->start();
    return QString();
}

QString Daemon::Stop(const QString &id)
{
    auto session = m_sessions.value(id);
    if (!session) {
        return i18nc("@info an answer of the Throw service; %1 the device's identity", "no Throw to %1 is running", id);
    }
    session->stop();
    return QString();
}

QString Daemon::DeviceInfo(const QString &id)
{
    const auto device = findDevice(id);
    if (!device) {
        return json(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 the identity asked for", "no device %1 has been found", id)}});
    }
    if (device->dlna) {
        // a television is asked nothing of Cast's: what it said of itself is in its description and its Sink
        return json(describe(*device));
    }
    setDelayedReply(true);
    auto &request = m_info[id];
    request.replies.append(message().createReply());
    if (request.pending) {
        return QString();
    }
    request.info = describe(*device);
    request.pending = 3;

    // what the device says about itself without an account: /setup/eureka_info, HTTPS on 8443 first, plain HTTP on 8008
    // after, an empty Host header after a 403 (pychromecast 14.1.1 dial.py: get_device_info, _urlopen)
    auto ask = [this, id, device](const QString &params, const QString &key) {
        auto attempt = std::make_shared<std::function<void(int)>>();
        *attempt = [this, id, device, params, key, attempt](int step) {
            const bool secure = step < 2;
            const QString url = QStringLiteral("%1://%2:%3/setup/eureka_info?params=%4")
                                    .arg(secure ? QStringLiteral("https") : QStringLiteral("http"), hostFor(*device))
                                    .arg(secure ? 8443 : 8008)
                                    .arg(params);
            QNetworkRequest req{QUrl(url)};
            req.setTransferTimeout(AskTimeoutMs);
            req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
            if (step % 2) {
                req.setRawHeader("Host", "");
            }
            QNetworkReply *reply = m_network.get(req);
            if (secure) {
                connect(reply, &QNetworkReply::sslErrors, reply, [reply] {
                    reply->ignoreSslErrors(); // the device's own certificate, as every public sender accepts it
                });
            }
            connect(reply, &QNetworkReply::finished, this, [this, id, url, reply, step, key, attempt] {
                reply->deleteLater();
                const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                if (reply->error() == QNetworkReply::NoError) {
                    QJsonObject got = QJsonDocument::fromJson(reply->readAll()).object();
                    got.insert(QStringLiteral("source"), url);
                    m_info[id].info.insert(key, got);
                } else if (status == 403 && step % 2 == 0) {
                    (*attempt)(step + 1);
                    return;
                } else if (step < 2) {
                    (*attempt)(2);
                    return;
                } else {
                    m_info[id].info.insert(key, QJsonObject{{QStringLiteral("source"), url}, {QStringLiteral("status"), status},
                                                           {QStringLiteral("error"), reply->errorString()}});
                }
                finishInfo(id);
            });
        };
        (*attempt)(0);
    };
    ask(QStringLiteral("device_info,name"), QStringLiteral("eureka"));
    ask(QStringLiteral("build_info"), QStringLiteral("build"));

    // the platform receiver's status: volume and its kind, standby, the running application
    auto channel = new CastChannel(this);
    auto timer = new QTimer(channel);
    timer->setSingleShot(true);
    auto done = [this, id, channel](const QJsonObject &value) {
        if (channel->property("done").toBool()) {
            return;
        }
        channel->setProperty("done", true);
        m_info[id].info.insert(QStringLiteral("receiver"), value);
        channel->close();
        channel->deleteLater();
        finishInfo(id);
    };
    connect(channel, &CastChannel::ready, channel, [channel] {
        channel->getStatus();
    });
    connect(channel, &CastChannel::receiverStatus, channel, [done](const QJsonObject &status) {
        done(status);
    });
    connect(channel, &CastChannel::closed, channel, [done](const QString &why) {
        done(QJsonObject{{QStringLiteral("error"), why}});
    });
    connect(timer, &QTimer::timeout, channel, [done] {
        done(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 a number of seconds", "no answer within %1 seconds", AskTimeoutMs / 1000)}});
    });
    timer->start(AskTimeoutMs);
    channel->open(device->address.isNull() ? device->host : device->address.toString(), device->port);
    return QString();
}

void Daemon::finishInfo(const QString &id)
{
    auto &request = m_info[id];
    if (--request.pending > 0) {
        return;
    }
    const QString answer = json(request.info);
    for (auto &reply : request.replies) {
        reply << answer;
        QDBusConnection::sessionBus().send(reply);
    }
    m_info.remove(id);
}

QString Daemon::SetVolume(const QString &id, double level, int muted)
{
    const auto device = findDevice(id);
    if (!device) {
        return json(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 the identity asked for", "no device %1 has been found", id)}});
    }
    setDelayedReply(true);
    const QDBusMessage reply = message().createReply();
    auto channel = new CastChannel(this);
    auto timer = new QTimer(channel);
    timer->setSingleShot(true);
    auto finish = [channel, reply](const QJsonObject &value) {
        if (channel->property("done").toBool()) {
            return;
        }
        channel->setProperty("done", true);
        QDBusMessage answer = reply;
        answer << json(value);
        QDBusConnection::sessionBus().send(answer);
        channel->close();
        channel->deleteLater();
    };
    connect(channel, &CastChannel::ready, channel, [channel, level, muted] {
        const int request = channel->setVolume(level < 0 ? std::nullopt : std::optional<double>(level),
                                               muted < 0 ? std::nullopt : std::optional<bool>(muted != 0));
        channel->setProperty("request", request);
    });
    connect(channel, &CastChannel::receiverStatus, channel, [channel, finish](const QJsonObject &status, int requestId) {
        if (requestId && requestId == channel->property("request").toInt()) {
            // what the device holds now, read back from its answer, never what was asked
            finish(QJsonObject{{QStringLiteral("volume"), volumeOf(status)}});
        }
    });
    connect(channel, &CastChannel::requestRefused, channel, [finish](const QString &type, const QString &reason) {
        finish(QJsonObject{{QStringLiteral("error"), QString(type + QLatin1Char(' ') + reason)}});
    });
    connect(channel, &CastChannel::closed, channel, [finish](const QString &why) {
        finish(QJsonObject{{QStringLiteral("error"), why}});
    });
    connect(timer, &QTimer::timeout, channel, [finish] {
        finish(QJsonObject{{QStringLiteral("error"), i18nc("@info an answer of the Throw service; %1 a number of seconds", "no answer within %1 seconds", AskTimeoutMs / 1000)}});
    });
    timer->start(AskTimeoutMs);
    channel->open(device->address.isNull() ? device->host : device->address.toString(), device->port);
    return QString();
}

} // namespace Throw
