// SPDX-License-Identifier: GPL-3.0-or-later
// weather-loop-frames: a native weather loop as frame pairs and back, so a state of an approved icon is made from the
// approved loop's own frames without moving either projection.
//   weather-loop-frames split LOOP DIR   every frame of LOOP as DIR/NNN-left.png and DIR/NNN-right.png (16-bit RGBA,
//                                        straight alpha), DIR/frames.txt (index and duration in milliseconds a line),
//                                        DIR/profile.icc (the views' ICC profile, when they have one) and
//                                        DIR/packet.xml (the loop's JXLStereo packet)
//   weather-loop-frames join DIR LOOP    the frame pairs of DIR as a lossless 16-bit JPEG XL loop, side by side left
//                                        first, with the same durations, ICC profile and JXLStereo packet
#include <QColorSpace>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QImage>
#include <QTextStream>
#include <jxl/encode.h>
#include <stereo-layer/animatedpicture.h>

#include <cstdio>
#include <cstdlib>
#include <memory>

namespace {
void require(bool ok, const char *operation)
{
    if (!ok) {
        std::fprintf(stderr, "%s\n", operation);
        std::exit(EXIT_FAILURE);
    }
}

// The loop's own JXLStereo packet: the container's "xml " box that names the side-by-side layout
QByteArray packetOf(const QString &path)
{
    QFile file(path);
    require(file.open(QIODevice::ReadOnly), "Open the loop");
    const QByteArray data = file.readAll();
    qsizetype offset = 0;
    while (offset + 8 <= data.size()) {
        const quint32 size = (quint8(data[offset]) << 24) | (quint8(data[offset + 1]) << 16) | (quint8(data[offset + 2]) << 8)
            | quint8(data[offset + 3]);
        require(size >= 8 && offset + size <= data.size(), "Read the loop's container boxes");
        if (data.mid(offset + 4, 4) == "xml ") {
            const QByteArray payload = data.mid(offset + 8, size - 8);
            if (payload.contains("sideBySideLeftFirst")) {
                return payload;
            }
        }
        offset += size;
    }
    require(false, "The loop has no JXLStereo packet");
    return {};
}

QString framePath(const QString &directory, int index, const char *eye)
{
    return QStringLiteral("%1/%2-%3.png").arg(directory).arg(index, 3, 10, QLatin1Char('0')).arg(QLatin1String(eye));
}

int split(const QString &source, const QString &directory)
{
    Stereo::AnimatedPicture animation(source);
    require(animation.duration() > 0 && animation.reason().isEmpty(), "Read the loop");
    require(QDir().mkpath(directory), "Create the frames folder");
    QFile list(directory + QStringLiteral("/frames.txt"));
    require(list.open(QIODevice::WriteOnly | QIODevice::Truncate), "Write frames.txt");
    QTextStream out(&list);
    int index = 0;
    for (qint64 time = 0; time < animation.duration(); ++index) {
        const qint64 next = animation.nextFrameTime(time);
        require(next > time && next <= animation.duration(), "Expected an infinite native loop");
        const auto pair = animation.pairAt(time);
        require(pair.isStereo() && pair.left.format() == QImage::Format_RGBA64 && pair.right.format() == QImage::Format_RGBA64,
                "Expected two straight-alpha 16-bit views");
        require(pair.left.size() == pair.right.size() && pair.left.colorSpace() == pair.right.colorSpace(), "The eyes differ");
        require(pair.left.save(framePath(directory, index, "left")) && pair.right.save(framePath(directory, index, "right")),
                "Save a frame pair");
        if (index == 0) {
            const QByteArray profile = pair.left.colorSpace().iccProfile();
            if (!profile.isEmpty()) {
                QFile icc(directory + QStringLiteral("/profile.icc"));
                require(icc.open(QIODevice::WriteOnly) && icc.write(profile) == profile.size(), "Write profile.icc");
            }
        }
        out << index << ' ' << (next - time) << '\n';
        time = next;
    }
    QFile packet(directory + QStringLiteral("/packet.xml"));
    const QByteArray bytes = packetOf(source);
    require(packet.open(QIODevice::WriteOnly) && packet.write(bytes) == bytes.size(), "Write packet.xml");
    std::printf("%d frames, %lld ms\n", index, static_cast<long long>(animation.duration()));
    return 0;
}

int join(const QString &directory, const QString &target)
{
    QFile list(directory + QStringLiteral("/frames.txt"));
    require(list.open(QIODevice::ReadOnly), "Read frames.txt");
    QList<std::pair<int, qint64>> frames;
    QTextStream in(&list);
    while (!in.atEnd()) {
        int index = 0;
        qint64 duration = 0;
        in >> index >> duration;
        if (in.status() == QTextStream::Ok && duration > 0) {
            frames.append({index, duration});
        }
    }
    require(!frames.isEmpty(), "No frames listed");
    QByteArray profile;
    QFile icc(directory + QStringLiteral("/profile.icc"));
    if (icc.open(QIODevice::ReadOnly)) {
        profile = icc.readAll();
    }
    QFile packetFile(directory + QStringLiteral("/packet.xml"));
    require(packetFile.open(QIODevice::ReadOnly), "Read packet.xml");
    const QByteArray packet = packetFile.readAll();
    require(packet.contains("sideBySideLeftFirst"), "packet.xml is not a JXLStereo packet");

    std::unique_ptr<JxlEncoder, decltype(&JxlEncoderDestroy)> encoder(JxlEncoderCreate(nullptr), JxlEncoderDestroy);
    auto *enc = encoder.get();
    require(enc && JxlEncoderUseBoxes(enc) == JXL_ENC_SUCCESS, "Enable JPEG XL container boxes");
    QImage first(framePath(directory, frames.first().first, "left"));
    require(!first.isNull(), "Read the first frame");
    const QSize size = first.size();
    JxlBasicInfo info;
    JxlEncoderInitBasicInfo(&info);
    info.xsize = size.width() * 2;
    info.ysize = size.height();
    info.bits_per_sample = 16;
    info.num_extra_channels = 1;
    info.alpha_bits = 16;
    info.uses_original_profile = JXL_TRUE;
    info.have_animation = JXL_TRUE;
    info.animation.tps_numerator = 1000;
    info.animation.tps_denominator = 1;
    info.animation.num_loops = 0;
    require(JxlEncoderSetBasicInfo(enc, &info) == JXL_ENC_SUCCESS, "Set JPEG XL basic info");
    if (!profile.isEmpty()) {
        require(JxlEncoderSetICCProfile(enc, reinterpret_cast<const uint8_t *>(profile.constData()), profile.size()) == JXL_ENC_SUCCESS,
                "Keep the source ICC profile");
    } else {
        JxlColorEncoding colour;
        JxlColorEncodingSetToSRGB(&colour, JXL_FALSE);
        require(JxlEncoderSetColorEncoding(enc, &colour) == JXL_ENC_SUCCESS, "Keep source sRGB");
    }
    auto *settings = JxlEncoderFrameSettingsCreate(enc, nullptr);
    require(JxlEncoderSetFrameLossless(settings, JXL_TRUE) == JXL_ENC_SUCCESS, "Set lossless JPEG XL mode");
    require(JxlEncoderFrameSettingsSetOption(settings, JXL_ENC_FRAME_SETTING_EFFORT, 3) == JXL_ENC_SUCCESS, "Set encoder effort");
    const JxlPixelFormat format{4, JXL_TYPE_UINT16, JXL_NATIVE_ENDIAN, 0};
    for (const auto &[index, duration] : frames) {
        const QImage left = QImage(framePath(directory, index, "left")).convertToFormat(QImage::Format_RGBA64);
        const QImage right = QImage(framePath(directory, index, "right")).convertToFormat(QImage::Format_RGBA64);
        require(left.size() == size && right.size() == size, "A frame pair has another size");
        QImage frame(2 * size.width(), size.height(), QImage::Format_RGBA64);
        for (int y = 0; y < size.height(); ++y) {
            auto *row = reinterpret_cast<QRgba64 *>(frame.scanLine(y));
            std::copy_n(reinterpret_cast<const QRgba64 *>(left.constScanLine(y)), size.width(), row);
            std::copy_n(reinterpret_cast<const QRgba64 *>(right.constScanLine(y)), size.width(), row + size.width());
        }
        JxlFrameHeader header;
        JxlEncoderInitFrameHeader(&header);
        header.duration = duration;
        require(JxlEncoderSetFrameHeader(settings, &header) == JXL_ENC_SUCCESS, "Keep the frame's duration");
        require(JxlEncoderAddImageFrame(settings, &format, frame.constBits(), frame.sizeInBytes()) == JXL_ENC_SUCCESS, "Add a frame");
    }
    require(JxlEncoderAddBox(enc, "xml ", reinterpret_cast<const uint8_t *>(packet.constData()), packet.size(), JXL_FALSE) == JXL_ENC_SUCCESS,
            "Copy the JXLStereo packet");
    JxlEncoderCloseInput(enc);
    QFile output(target);
    require(output.open(QIODevice::WriteOnly | QIODevice::Truncate), "Open the output loop");
    uint8_t bytes[65536];
    for (;;) {
        auto *next = bytes;
        size_t available = sizeof(bytes);
        const auto status = JxlEncoderProcessOutput(enc, &next, &available);
        const auto length = next - bytes;
        require(output.write(reinterpret_cast<const char *>(bytes), length) == length, "Write JPEG XL");
        if (status == JXL_ENC_SUCCESS) {
            break;
        }
        require(status == JXL_ENC_NEED_MORE_OUTPUT, "Finish JPEG XL");
    }
    output.close();
    // read back through the layer, as the desktop reads it: same frames, same durations
    Stereo::AnimatedPicture result(target);
    qint64 total = 0;
    for (const auto &frame : frames) {
        total += frame.second;
    }
    require(result.duration() == total && result.reason().isEmpty() && result.pairAt(0).isStereo(), "Read the finished loop back");
    std::printf("%lld frames, %lld ms\n", static_cast<long long>(frames.size()), static_cast<long long>(total));
    return 0;
}
}

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    if (argc != 4) {
        std::fprintf(stderr, "usage: weather-loop-frames split LOOP DIR | join DIR LOOP\n");
        return 64;
    }
    const QString mode = QString::fromLatin1(argv[1]);
    const QString a = QString::fromLocal8Bit(argv[2]);
    const QString b = QString::fromLocal8Bit(argv[3]);
    if (mode == QLatin1String("split")) {
        return split(a, b);
    }
    if (mode == QLatin1String("join")) {
        return join(a, b);
    }
    return 64;
}
