// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

#include "openrgbprotocol.h"

#include <QtEndian>

namespace OpenRgb
{
namespace
{
// Every field is little-endian (OpenRGB copies its structures with memcpy on little-endian machines); a read past the end
// marks the reader failed instead of reading outside the packet.
class Reader
{
public:
    explicit Reader(const QByteArray &data)
        : m_data(data)
    {
    }
    bool failed() const
    {
        return m_failed;
    }
    int position() const
    {
        return m_pos;
    }
    bool skip(qsizetype count)
    {
        if (count < 0 || m_pos + count > m_data.size()) {
            m_failed = true;
            return false;
        }
        m_pos += count;
        return true;
    }
    quint16 u16()
    {
        if (!has(2)) {
            return 0;
        }
        const quint16 v = qFromLittleEndian<quint16>(m_data.constData() + m_pos);
        m_pos += 2;
        return v;
    }
    quint32 u32()
    {
        if (!has(4)) {
            return 0;
        }
        const quint32 v = qFromLittleEndian<quint32>(m_data.constData() + m_pos);
        m_pos += 4;
        return v;
    }
    QString string16()
    {
        const quint16 length = u16();
        if (!has(length)) {
            return {};
        }
        QByteArray bytes = m_data.mid(m_pos, length);
        m_pos += length;
        const qsizetype nul = bytes.indexOf('\0');
        if (nul >= 0) {
            bytes.truncate(nul);
        }
        return QString::fromUtf8(bytes);
    }

private:
    bool has(qsizetype count)
    {
        if (m_failed || m_pos + count > m_data.size()) {
            m_failed = true;
            return false;
        }
        return true;
    }
    const QByteArray &m_data;
    int m_pos = 0;
    bool m_failed = false;
};

void skipMode(Reader &r, quint32 protocol)
{
    r.string16(); // name
    if (protocol < 6) {
        r.u32(); // value
    }
    r.u32(); // flags
    r.u32(); // speed_min
    r.u32(); // speed_max
    if (protocol >= 3) {
        r.u32(); // brightness_min
        r.u32(); // brightness_max
    }
    r.u32(); // colors_min
    r.u32(); // colors_max
    r.u32(); // speed
    if (protocol >= 3) {
        r.u32(); // brightness
    }
    r.u32(); // direction
    r.u32(); // color_mode
    const quint16 colors = r.u16();
    r.skip(qsizetype(colors) * 4);
}

void skipZone(Reader &r, quint32 protocol)
{
    r.string16(); // name
    r.u32(); // type
    r.u32(); // leds_min
    r.u32(); // leds_max
    r.u32(); // leds_count
    r.skip(r.u16()); // matrix map: its length, then height, width and the map
    if (protocol >= 4) {
        const quint16 segments = r.u16();
        for (int i = 0; i < segments && !r.failed(); ++i) {
            r.string16();
            r.u32(); // type
            r.u32(); // start_idx
            r.u32(); // leds_count
            if (protocol >= 6) {
                r.skip(r.u16()); // segment matrix map
                r.u32(); // flags
            }
        }
    }
    if (protocol >= 5) {
        r.u32(); // flags
    }
    if (protocol >= 6) {
        r.u32(); // active_mode
        const quint16 modes = r.u16();
        for (int i = 0; i < modes && !r.failed(); ++i) {
            skipMode(r, protocol);
        }
        r.string16(); // display name
    }
}
}

bool Controller::allBlack() const
{
    for (quint32 c : colors) {
        if ((c & 0x00FFFFFF) != 0) {
            return false;
        }
    }
    return true;
}

QByteArray u32(quint32 value)
{
    QByteArray out(4, '\0');
    qToLittleEndian<quint32>(value, out.data());
    return out;
}

QByteArray packet(quint32 deviceId, quint32 packetId, const QByteArray &body)
{
    QByteArray out("ORGB", 4);
    out += u32(deviceId);
    out += u32(packetId);
    out += u32(quint32(body.size()));
    out += body;
    return out;
}

QByteArray cString(const QString &text)
{
    QByteArray out = text.toUtf8();
    out.append('\0');
    return out;
}

bool readHeader(const QByteArray &buffer, Header *header)
{
    if (buffer.size() < HeaderSize || !buffer.startsWith("ORGB")) {
        return false;
    }
    header->deviceId = qFromLittleEndian<quint32>(buffer.constData() + 4);
    header->packetId = qFromLittleEndian<quint32>(buffer.constData() + 8);
    header->size = qFromLittleEndian<quint32>(buffer.constData() + 12);
    return true;
}

QList<quint32> parseControllerIds(const QByteArray &body, quint32 protocol, quint32 *count)
{
    Reader r(body);
    const quint32 n = r.u32();
    if (count) {
        *count = n;
    }
    QList<quint32> ids;
    for (quint32 i = 0; i < n && !r.failed(); ++i) {
        // protocol 6 lists a unique id per controller; before it, the index is the id
        const quint32 id = protocol >= 6 ? r.u32() : i;
        if (!r.failed()) {
            ids.append(id);
        }
    }
    return ids;
}

Controller parseController(const QByteArray &body, quint32 protocol)
{
    Controller c;
    Reader r(body);
    const quint32 dataSize = r.u32();
    r.u32(); // type
    c.name = r.string16();
    if (protocol >= 1) {
        c.vendor = r.string16();
    }
    r.string16(); // description
    r.string16(); // version
    r.string16(); // serial
    r.string16(); // location
    const quint16 modes = r.u16();
    r.u32(); // active_mode
    for (int i = 0; i < modes && !r.failed(); ++i) {
        skipMode(r, protocol);
    }
    const quint16 zones = r.u16();
    for (int i = 0; i < zones && !r.failed(); ++i) {
        skipZone(r, protocol);
    }
    const quint16 leds = r.u16();
    for (int i = 0; i < leds && !r.failed(); ++i) {
        r.string16();
        if (protocol < 6) {
            r.u32(); // value
        }
    }
    c.ledCount = leds;
    const quint16 colors = r.u16();
    for (int i = 0; i < colors && !r.failed(); ++i) {
        c.colors.append(r.u32());
    }
    if (protocol >= 5) {
        const quint16 names = r.u16();
        for (int i = 0; i < names && !r.failed(); ++i) {
            r.string16();
        }
        r.u32(); // flags
    }
    if (protocol >= 6) {
        const QString displayName = r.string16();
        if (!displayName.isEmpty()) {
            c.name = displayName;
        }
        r.skip(r.u32()); // configuration
    }
    // The block says its own size: a parse that does not end exactly there read the layout wrong, so nothing of it is used
    c.valid = !r.failed() && quint32(r.position()) == dataSize && dataSize == quint32(body.size());
    return c;
}

bool parseSignalUpdate(const QByteArray &body, quint32 protocol, quint32 *reason, QList<quint32> *colors, Controller *controller)
{
    Reader r(body);
    const quint32 size = r.u32();
    *reason = r.u32();
    if (r.failed() || size != quint32(body.size())) {
        return false;
    }
    if (*reason == UpdateReasonLeds) {
        const quint16 count = r.u16();
        colors->clear();
        for (int i = 0; i < count && !r.failed(); ++i) {
            colors->append(r.u32());
        }
        return !r.failed() && r.position() == body.size();
    }
    // the controller's description, as a controller data reply has it: its own size first
    *controller = parseController(u32(size - 4) + body.mid(8), protocol);
    return controller->valid;
}

QStringList parseProfileList(const QByteArray &body)
{
    Reader r(body);
    r.u32(); // data_size
    const quint16 count = r.u16();
    QStringList names;
    for (int i = 0; i < count && !r.failed(); ++i) {
        const QString name = r.string16();
        if (!r.failed()) {
            names.append(name);
        }
    }
    return names;
}

QString parseCString(const QByteArray &body)
{
    QByteArray bytes = body;
    const qsizetype nul = bytes.indexOf('\0');
    if (nul >= 0) {
        bytes.truncate(nul);
    }
    return QString::fromUtf8(bytes);
}

QByteArray updateLedsBody(int colorCount, quint32 color)
{
    QByteArray out;
    const quint32 dataSize = 4 + 2 + quint32(colorCount) * 4;
    out += u32(dataSize);
    QByteArray count(2, '\0');
    qToLittleEndian<quint16>(quint16(colorCount), count.data());
    out += count;
    for (int i = 0; i < colorCount; ++i) {
        out += u32(color);
    }
    return out;
}

QByteArray ackBody(quint32 packetId, quint32 status)
{
    return u32(packetId) + u32(status);
}
}
